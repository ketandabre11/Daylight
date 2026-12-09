import Foundation

public struct DailyAllowanceRecord: Codable, Identifiable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable {
        case active
        case settled
    }

    public var id: UUID
    public var tenantId: String
    public var localDateKey: String
    public var date: Date
    public var timeZoneId: String
    public var allowanceCents: MoneyCents
    public var eligibleSpendingCents: MoneyCents
    public var excludedFixedCategories: [AustralianCategory]
    public var status: Status
    public var updatedAt: Date

    public var remainingCents: MoneyCents {
        allowanceCents - eligibleSpendingCents
    }

    public var unspentContributionCents: MoneyCents {
        status == .settled ? max(0, remainingCents) : 0
    }
}

public struct UnspentBalanceEntry: Codable, Identifiable, Equatable, Sendable {
    public enum EntryType: String, Codable, CaseIterable, Identifiable, Sendable {
        case dailyContribution = "daily_contribution"
        case withdrawal
        case adjustment

        public var id: String { rawValue }
    }

    public var id: UUID
    public var tenantId: String
    public var date: Date
    public var localDateKey: String
    public var type: EntryType
    /// Contributions are positive; withdrawals are negative; adjustments may be either sign.
    public var amountCents: MoneyCents
    public var sourceDailyAllowanceId: UUID?
    public var note: String
    public var createdAt: Date
}

public enum DailyAllowanceLedgerService {
    @discardableResult
    public static func reconcile(
        workspace: inout TenantWorkspaceSnapshot,
        referenceDate: Date,
        archivedCategories: Set<AustralianCategory> = [],
        allowanceForDate: (Date) -> MoneyCents
    ) -> Bool {
        let originalRecords = workspace.dailyAllowanceRecords
        let originalEntries = workspace.unspentBalanceEntries
        let timeZoneId = workspace.profile.timeZoneId
        let calendar = AustralianDateHelper.calendar(for: timeZoneId)
        let today = calendar.startOfDay(for: referenceDate)
        let todayKey = localDateKey(for: today, calendar: calendar)

        if !workspace.dailyAllowanceRecords.contains(where: {
            $0.localDateKey == todayKey && $0.timeZoneId == timeZoneId
        }) {
            let activeRecordIndex = workspace.dailyAllowanceRecords.firstIndex { record in
                guard record.status == .active else { return false }
                let recordCalendar = AustralianDateHelper.calendar(for: record.timeZoneId)
                let start = recordCalendar.startOfDay(for: record.date)
                guard let end = recordCalendar.date(byAdding: .day, value: 1, to: start) else { return false }
                return referenceDate >= start && referenceDate < end
            }
            if let activeRecordIndex {
                // Preserve the open day's allowance while rebasing its local-day boundary after a time-zone change.
                workspace.dailyAllowanceRecords[activeRecordIndex].date = today
                workspace.dailyAllowanceRecords[activeRecordIndex].localDateKey = todayKey
                workspace.dailyAllowanceRecords[activeRecordIndex].timeZoneId = timeZoneId
                workspace.dailyAllowanceRecords[activeRecordIndex].updatedAt = referenceDate
            } else if workspace.dailyAllowanceRecords.isEmpty {
                // Start history now rather than manufacturing unverified records for earlier dates.
                workspace.dailyAllowanceRecords.append(
                    makeRecord(
                        tenantId: workspace.tenantId,
                        date: today,
                        timeZoneId: timeZoneId,
                        allowanceCents: allowanceForDate(today),
                        fixedCommitments: workspace.fixedCommitments,
                        archivedCategories: archivedCategories,
                        updatedAt: referenceDate,
                        calendar: calendar
                    )
                )
            } else if let lastRecord = workspace.dailyAllowanceRecords.max(by: { $0.date < $1.date }) {
                var cursor = calendar.startOfDay(for: lastRecord.date)
                while let nextDay = calendar.date(byAdding: .day, value: 1, to: cursor),
                      calendar.startOfDay(for: nextDay) < today {
                    cursor = calendar.startOfDay(for: nextDay)
                    let key = localDateKey(for: cursor, calendar: calendar)
                    if !workspace.dailyAllowanceRecords.contains(where: {
                        $0.localDateKey == key && $0.timeZoneId == timeZoneId
                    }) {
                        workspace.dailyAllowanceRecords.append(
                            makeRecord(
                                tenantId: workspace.tenantId,
                                date: cursor,
                                timeZoneId: timeZoneId,
                                allowanceCents: allowanceForDate(cursor),
                                fixedCommitments: workspace.fixedCommitments,
                                archivedCategories: archivedCategories,
                                updatedAt: referenceDate,
                                calendar: calendar
                            )
                        )
                    }
                }

                workspace.dailyAllowanceRecords.append(
                    makeRecord(
                        tenantId: workspace.tenantId,
                        date: today,
                        timeZoneId: timeZoneId,
                        allowanceCents: allowanceForDate(today),
                        fixedCommitments: workspace.fixedCommitments,
                        archivedCategories: archivedCategories,
                        updatedAt: referenceDate,
                        calendar: calendar
                    )
                )
            }
        }

        for index in workspace.dailyAllowanceRecords.indices {
            var record = workspace.dailyAllowanceRecords[index]
            let recordCalendar = AustralianDateHelper.calendar(for: record.timeZoneId)
            let start = recordCalendar.startOfDay(for: record.date)
            guard let end = recordCalendar.date(byAdding: .day, value: 1, to: start) else { continue }

            // A zero-value onboarding placeholder may be initialized once the user configures a budget.
            if record.status == .active,
               record.allowanceCents == 0,
               record.eligibleSpendingCents == 0 {
                let configuredAllowance = allowanceForDate(start)
                if configuredAllowance != 0 {
                    record.allowanceCents = configuredAllowance
                    record.updatedAt = referenceDate
                    workspace.dailyAllowanceRecords[index] = record
                }
            }

            let spending = workspace.transactions.reduce(MoneyCents(0)) { total, transaction in
                guard transaction.occurredAt >= start && transaction.occurredAt < end else { return total }
                return total + FinancialCalculationEngine.netSpendContributionCents(
                    for: transaction,
                    includeFixedCategories: false,
                    excludedFixedCategories: Set(record.excludedFixedCategories)
                )
            }
            let status: DailyAllowanceRecord.Status = referenceDate >= end ? .settled : .active
            if record.eligibleSpendingCents != spending || record.status != status {
                record.eligibleSpendingCents = spending
                record.status = status
                record.updatedAt = referenceDate
                workspace.dailyAllowanceRecords[index] = record
            }

            guard record.status == .settled else { continue }
            let contribution = record.unspentContributionCents
            if let entryIndex = workspace.unspentBalanceEntries.firstIndex(where: {
                $0.type == .dailyContribution && $0.sourceDailyAllowanceId == record.id
            }) {
                if workspace.unspentBalanceEntries[entryIndex].amountCents != contribution {
                    workspace.unspentBalanceEntries[entryIndex].amountCents = contribution
                }
            } else {
                workspace.unspentBalanceEntries.append(
                    UnspentBalanceEntry(
                        id: UUID(),
                        tenantId: workspace.tenantId,
                        date: record.date,
                        localDateKey: record.localDateKey,
                        type: .dailyContribution,
                        amountCents: contribution,
                        sourceDailyAllowanceId: record.id,
                        note: "Unspent allowance for \(record.localDateKey)",
                        createdAt: referenceDate
                    )
                )
            }
        }

        workspace.dailyAllowanceRecords.sort { $0.date < $1.date }
        return originalRecords != workspace.dailyAllowanceRecords
            || originalEntries != workspace.unspentBalanceEntries
    }

    public static func localDateKey(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    private static func makeRecord(
        tenantId: String,
        date: Date,
        timeZoneId: String,
        allowanceCents: MoneyCents,
        fixedCommitments: [FixedCommitment],
        archivedCategories: Set<AustralianCategory>,
        updatedAt: Date,
        calendar: Calendar
    ) -> DailyAllowanceRecord {
        DailyAllowanceRecord(
            id: UUID(),
            tenantId: tenantId,
            localDateKey: localDateKey(for: date, calendar: calendar),
            date: date,
            timeZoneId: timeZoneId,
            allowanceCents: allowanceCents,
            eligibleSpendingCents: 0,
            excludedFixedCategories: Array(
                FinancialCalculationEngine.effectiveFixedCommitmentCategories(
                    fixedCommitments: fixedCommitments,
                    archivedCategories: archivedCategories
                )
            ),
            status: .active,
            updatedAt: updatedAt
        )
    }
}
