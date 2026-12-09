import SwiftUI

public struct UnspentBalanceHistoryView: View {
    @Bindable private var store: DaylightStore
    public let isAmountsHidden: Bool
    @State private var filter: HistoryFilter = .allTime
    @State private var selectedRecord: DailyAllowanceRecord?
    @State private var selectedAction: BalanceAction?

    private enum HistoryFilter: String, CaseIterable, Identifiable {
        case thisWeek = "This Week"
        case thisMonth = "This Month"
        case lastMonth = "Last Month"
        case allTime = "All Time"

        var id: String { rawValue }
    }

    fileprivate enum BalanceAction: String, Identifiable {
        case withdrawal
        case adjustment

        var id: String { rawValue }
    }

    public init(store: DaylightStore, isAmountsHidden: Bool) {
        self.store = store
        self.isAmountsHidden = isAmountsHidden
    }

    private var filterInterval: DateInterval? {
        let calendar = AustralianDateHelper.calendar(for: store.profile.timeZoneId)
        switch filter {
        case .thisWeek:
            return calendar.dateInterval(of: .weekOfYear, for: store.referenceDate)
        case .thisMonth:
            return calendar.dateInterval(of: .month, for: store.referenceDate)
        case .lastMonth:
            guard let thisMonth = calendar.dateInterval(of: .month, for: store.referenceDate) else { return nil }
            return calendar.dateInterval(of: .month, for: thisMonth.start.addingTimeInterval(-1))
        case .allTime:
            return nil
        }
    }

    private var visibleDailyRecords: [DailyAllowanceRecord] {
        store.settledDailyAllowanceRecords.filter { record in
            guard let interval = filterInterval else { return true }
            return interval.contains(record.date)
        }
    }

    private var visibleManualEntries: [UnspentBalanceEntry] {
        store.unspentBalanceEntries.filter { entry in
            guard entry.type != .dailyContribution else { return false }
            guard let interval = filterInterval else { return true }
            return interval.contains(entry.date)
        }
    }

    public var body: some View {
        List {
                Section {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Available Unspent Balance")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)
                        Text(formatted(store.unspentBalanceCents))
                            .font(DaylightTypography.financialAmount(size: 30, weight: .bold))
                            .monospacedDigit()
                        Text("Completed-day contributions do not change your daily Safe-to-Spend allowance.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 5)
                }

                Section {
                    Picker("History period", selection: $filter) {
                        ForEach(HistoryFilter.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                }

                Section("Completed days") {
                    if visibleDailyRecords.isEmpty {
                        ContentUnavailableView(
                            "No completed days yet",
                            systemImage: "calendar",
                            description: Text("Unspent contributions appear here after a local day is complete.")
                        )
                    } else {
                        ForEach(visibleDailyRecords) { record in
                            Button {
                                selectedRecord = record
                            } label: {
                                HStack(spacing: DaylightTheme.Spacing.sm) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(AustralianDateHelper.formatMediumDate(record.date, timeZoneId: record.timeZoneId))
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text("Allowance \(formatted(record.allowanceCents)) · Spent \(formatted(record.eligibleSpendingCents))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 3) {
                                        Text(record.unspentContributionCents > 0 ? "+\(formatted(record.unspentContributionCents))" : formatted(0))
                                            .font(.subheadline.weight(.semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(
                                                record.unspentContributionCents > 0
                                                    ? DaylightTheme.positive
                                                    : DaylightTheme.textSecondary
                                            )
                                        Text(record.unspentContributionCents > 0 ? "Added" : "None added")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if !visibleManualEntries.isEmpty {
                    Section("Withdrawals and adjustments") {
                        ForEach(visibleManualEntries) { entry in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.type == .withdrawal ? "Withdrawal" : "Balance adjustment")
                                        .font(.subheadline.weight(.medium))
                                    Text("\(AustralianDateHelper.formatMediumDate(entry.date, timeZoneId: store.profile.timeZoneId)) · \(entry.note)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(formatted(entry.amountCents, showPlus: entry.amountCents > 0))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                            }
                        }
                    }
                }
        }
        .navigationTitle("Unspent Balance")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Withdraw", systemImage: "arrow.up.right") {
                        selectedAction = .withdrawal
                    }
                    Button("Adjust balance", systemImage: "slider.horizontal.3") {
                        selectedAction = .adjustment
                    }
                } label: {
                    Label("Manage", systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $selectedRecord) { record in
            UnspentDayDetailView(
                store: store,
                record: record,
                isAmountsHidden: isAmountsHidden
            )
        }
        .sheet(item: $selectedAction) { action in
            UnspentBalanceActionSheet(
                store: store,
                action: action,
                isAmountsHidden: isAmountsHidden
            )
        }
    }

    private func formatted(_ cents: MoneyCents, showPlus: Bool = false) -> String {
        isAmountsHidden ? "••••••" : AustralianMoneyFormatter.format(cents: cents, showPlusForPositive: showPlus)
    }
}

private struct UnspentDayDetailView: View {
    @Bindable var store: DaylightStore
    @Environment(\.dismiss) private var dismiss
    let record: DailyAllowanceRecord
    let isAmountsHidden: Bool

    private var dayTransactions: [TransactionRecord] {
        let calendar = AustralianDateHelper.calendar(for: record.timeZoneId)
        let start = calendar.startOfDay(for: record.date)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return store.transactions.filter { transaction in
            transaction.occurredAt >= start
                && transaction.occurredAt < end
                && FinancialCalculationEngine.netSpendContributionCents(
                    for: transaction,
                    includeFixedCategories: false,
                    excludedFixedCategories: Set(record.excludedFixedCategories)
                ) != 0
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Daily summary") {
                    amountRow("Allowance", amount: record.allowanceCents)
                    amountRow("Eligible spending", amount: -record.eligibleSpendingCents)
                    amountRow("Added to Unspent Balance", amount: record.unspentContributionCents)
                }

                Section("Eligible transactions") {
                    if dayTransactions.isEmpty {
                        Text("No eligible spending transactions recorded.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(dayTransactions) { transaction in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(transaction.merchantName)
                                        .font(.subheadline.weight(.medium))
                                    Text(transaction.category.displayName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(formatted(FinancialCalculationEngine.netSpendContributionCents(
                                    for: transaction,
                                    includeFixedCategories: false,
                                    excludedFixedCategories: Set(record.excludedFixedCategories)
                                )))
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                            }
                        }
                    }
                }
            }
            .navigationTitle(AustralianDateHelper.formatShortDate(record.date, timeZoneId: record.timeZoneId))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func amountRow(_ title: String, amount: MoneyCents) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(formatted(amount))
                .fontWeight(.semibold)
                .monospacedDigit()
        }
    }

    private func formatted(_ cents: MoneyCents) -> String {
        isAmountsHidden ? "••••••" : AustralianMoneyFormatter.format(cents: cents)
    }
}

private struct UnspentBalanceActionSheet: View {
    @Bindable var store: DaylightStore
    @Environment(\.dismiss) private var dismiss
    let action: UnspentBalanceHistoryView.BalanceAction
    let isAmountsHidden: Bool

    @State private var amountText = ""
    @State private var note = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section(action == .withdrawal ? "Withdraw from balance" : "Adjust balance") {
                    TextField(action == .withdrawal ? "Amount (AUD)" : "Signed amount (AUD)", text: $amountText)
                        .keyboardType(action == .withdrawal ? .decimalPad : .numbersAndPunctuation)
                    if action == .withdrawal {
                        LabeledContent("Available", value: isAmountsHidden ? "••••••" : AustralianMoneyFormatter.format(cents: store.unspentBalanceCents))
                    }
                    TextField(action == .withdrawal ? "Note (optional)" : "Reason for adjustment", text: $note)
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(DaylightTheme.negative)
                    }
                }

                Section {
                    Text(
                        action == .withdrawal
                            ? "This records a withdrawal from the tracked balance only; it does not transfer money or change account balances."
                            : "Use a positive amount to add funds or a negative amount to reduce the tracked balance. This does not change bank account balances."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(action == .withdrawal ? "Withdraw" : "Adjust Balance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                }
            }
        }
    }

    private func save() {
        guard let cents = parseCents(amountText) else {
            errorMessage = "Enter a valid amount with up to two decimal places."
            return
        }
        do {
            if action == .withdrawal {
                try store.withdrawUnspentBalance(amountCents: cents, note: note)
            } else {
                try store.adjustUnspentBalance(by: cents, note: note)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func parseCents(_ input: String) -> MoneyCents? {
        var value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        var sign: MoneyCents = 1
        if value.first == "-" {
            guard action == .adjustment else { return nil }
            sign = -1
            value.removeFirst()
        } else if value.first == "+" {
            guard action == .adjustment else { return nil }
            value.removeFirst()
        }
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2 else { return nil }
        let wholeGroups = parts[0].split(separator: ",", omittingEmptySubsequences: false)
        guard !wholeGroups.isEmpty,
              wholeGroups[0].count > 0,
              wholeGroups.allSatisfy({ $0.allSatisfy(\.isNumber) }) else { return nil }
        if wholeGroups.count > 1 {
            guard wholeGroups[0].count <= 3,
                  wholeGroups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        }
        let fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= 2, fraction.allSatisfy(\.isNumber) else { return nil }
        guard let dollars = Int64(wholeGroups.joined()) else { return nil }
        let paddedFraction = fraction.padding(toLength: 2, withPad: "0", startingAt: 0)
        let cents = Int64(paddedFraction) ?? 0
        let (wholeCents, overflow) = dollars.multipliedReportingOverflow(by: 100)
        guard !overflow else { return nil }
        let (total, addOverflow) = wholeCents.addingReportingOverflow(cents)
        guard !addOverflow else { return nil }
        return sign * total
    }
}
