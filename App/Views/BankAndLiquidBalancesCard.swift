import SwiftUI

/// Progressive-disclosure card on the Home dashboard that justifies and reconciles
/// everyday bank balances, unpaid bill reserves, total liquid cash, and debt separately
/// from the daily Safe-to-Spend allowance.
public struct BankAndLiquidBalancesCard: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public let summary: DailyAllowanceSummary
    public let accounts: [FinancialAccount]
    public let isAmountsHidden: Bool
    @Binding public var isExpanded: Bool
    public let onManageAccounts: () -> Void

    public init(
        summary: DailyAllowanceSummary,
        accounts: [FinancialAccount],
        isAmountsHidden: Bool,
        isExpanded: Binding<Bool>,
        onManageAccounts: @escaping () -> Void
    ) {
        self.summary = summary
        self.accounts = accounts
        self.isAmountsHidden = isAmountsHidden
        self._isExpanded = isExpanded
        self.onManageAccounts = onManageAccounts
    }

    // MARK: - Derived Account & Liquidity Figures

    private var activeAccounts: [FinancialAccount] {
        accounts.filter { $0.connectionStatus != .disconnected }
    }

    private var assetAccounts: [FinancialAccount] {
        activeAccounts.filter { $0.accountType.isAssetAccount }
    }

    private var nonEverydayAssetAccounts: [FinancialAccount] {
        assetAccounts.filter { $0.accountType != .everydayTransaction }
    }

    private var everydayCents: MoneyCents {
        summary.everydayAvailableBankBalanceCents
    }

    private var unpaidBillsCents: MoneyCents {
        max(0, summary.unpaidFixedCommitmentsRemainingCents)
    }

    private var cashAfterBillsCents: MoneyCents {
        summary.availableCashAfterCommitmentsCents
    }

    private var otherLiquidAssetCents: MoneyCents {
        nonEverydayAssetAccounts.reduce(MoneyCents(0)) { $0 + $1.availableBalanceCents }
    }

    private var totalLiquidCashCents: MoneyCents {
        everydayCents + otherLiquidAssetCents
    }

    private var totalDebtCents: MoneyCents {
        max(0, summary.totalCreditCardAndDebtBalanceCents)
    }

    private var netLiquidPositionCents: MoneyCents {
        totalLiquidCashCents - totalDebtCents
    }

    // MARK: - Theme Helpers

    private var primaryAccent: Color {
        colorScheme == .dark ? DaylightTheme.Lime.primary : DaylightTheme.accentEmerald
    }

    private var afterBillsTint: Color {
        cashAfterBillsCents >= 0 ? DaylightTheme.positive : DaylightTheme.cautionRed
    }

    private var netPositionTint: Color {
        netLiquidPositionCents >= 0 ? primaryAccent : DaylightTheme.cautionRed
    }

    private func formatted(_ cents: MoneyCents, showPlus: Bool = false) -> String {
        if isAmountsHidden { return "••••••" }
        return AustralianMoneyFormatter.format(cents: cents, showPlusForPositive: showPlus)
    }

    // MARK: - Body

    public var body: some View {
        DaylightGlassCard(padding: DaylightTheme.Spacing.cardPadding, isElevated: false) {
            VStack(alignment: .leading, spacing: DaylightTheme.Spacing.sm) {
                headerButton
                justifiedSummaryStrip

                if isExpanded {
                    expandedDetailsSection
                        .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Bank and Liquid Balances")
    }

    // MARK: - 1. Header Row

    private var headerButton: some View {
        Button {
            let anim: Animation? = reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84)
            withAnimation(anim) {
                isExpanded.toggle()
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? DaylightTheme.Lime.primary.opacity(0.14)
                                : DaylightTheme.sageSurface(for: colorScheme)
                        )
                        .frame(width: 40, height: 40)
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(DaylightTheme.glassBorder, lineWidth: 1)
                        )

                    Image(systemName: "building.columns.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(primaryAccent)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Bank & Liquid Balances")
                        .font(DaylightTypography.sectionTitle)
                        .foregroundStyle(DaylightTheme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)

                    Text("\(activeAccounts.count) active account\(activeAccounts.count == 1 ? "" : "s") • Separate from Safe-to-Spend")
                        .font(DaylightTypography.caption)
                        .foregroundStyle(DaylightTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DaylightTheme.textSecondary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .frame(width: 30, height: 30)
                    .background(
                        Circle()
                            .fill(
                                colorScheme == .dark
                                    ? Color.white.opacity(0.08)
                                    : DaylightTheme.lightCreamElevated
                            )
                            .overlay(Circle().stroke(DaylightTheme.glassBorder, lineWidth: 1))
                    )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(isExpanded ? "Collapse balance breakdown" : "Expand balance breakdown")
    }

    // MARK: - 2. Justified Summary Strip (Always Visible)

    private var justifiedSummaryStrip: some View {
        VStack(spacing: 9) {
            justifiedAmountRow(
                title: "Everyday account available",
                value: formatted(everydayCents),
                valueColor: DaylightTheme.textPrimary
            )

            justifiedAmountRow(
                title: "Unpaid bills reserved",
                value: formatted(-unpaidBillsCents),
                valueColor: unpaidBillsCents > 0 ? DaylightTheme.warning : DaylightTheme.textSecondary
            )

            Rectangle()
                .fill(DaylightTheme.dividerColor)
                .frame(height: 1)

            HStack(spacing: 8) {
                Image(systemName: cashAfterBillsCents >= 0 ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(afterBillsTint)

                Text("Cash after unpaid bills")
                    .font(DaylightTypography.subheadlineMedium.weight(.semibold))
                    .foregroundStyle(DaylightTheme.textPrimary)

                Spacer(minLength: 8)

                Text(formatted(cashAfterBillsCents))
                    .font(DaylightTypography.financialAmount(size: 17, weight: .bold))
                    .foregroundStyle(afterBillsTint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                    .fill(afterBillsTint.opacity(colorScheme == .dark ? 0.14 : 0.08))
            )
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                .fill(DaylightTheme.secondarySurface(for: colorScheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                .stroke(DaylightTheme.dividerColor, lineWidth: 1)
        )
    }

    // MARK: - 3. Expanded Reconciliation & Breakdown

    private var expandedDetailsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // A. Everyday Cash Justification Ladder
            VStack(alignment: .leading, spacing: 6) {
                sectionEyebrow("HOW EVERYDAY CASH COVERS BILLS")

                VStack(spacing: 8) {
                    justifiedAmountRow(
                        title: "Everyday account available",
                        value: formatted(everydayCents),
                        valueColor: DaylightTheme.textPrimary
                    )

                    justifiedAmountRow(
                        title: "Unpaid commitments this cycle",
                        value: unpaidBillsCents > 0 ? formatted(-unpaidBillsCents) : formatted(0),
                        valueColor: unpaidBillsCents > 0 ? DaylightTheme.warning : DaylightTheme.textSecondary
                    )

                    Rectangle()
                        .fill(DaylightTheme.dividerColor)
                        .frame(height: 1)

                    justifiedAmountRow(
                        title: "Cash ready after unpaid bills",
                        value: formatted(cashAfterBillsCents),
                        valueColor: afterBillsTint,
                        isBold: true
                    )

                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(primaryAccent)
                            .padding(.top, 1)

                        Text(billReconciliationNote)
                            .font(DaylightTypography.finePrint)
                            .foregroundStyle(DaylightTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 2)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                        .fill(DaylightTheme.secondarySurface(for: colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                        .stroke(DaylightTheme.dividerColor, lineWidth: 1)
                )
            }

            // B. Total Liquid & Net Cash Position
            VStack(alignment: .leading, spacing: 6) {
                sectionEyebrow("LIQUIDITY & NET CASH POSITION")

                VStack(spacing: 8) {
                    if totalLiquidCashCents > 0 || totalDebtCents > 0 {
                        liquidityProportionBar
                            .padding(.bottom, 2)
                    }

                    justifiedIconAmountRow(
                        icon: "building.columns.fill",
                        iconColor: primaryAccent,
                        title: "Everyday transaction cash",
                        value: formatted(everydayCents),
                        valueColor: DaylightTheme.textPrimary
                    )

                    if !nonEverydayAssetAccounts.isEmpty || otherLiquidAssetCents != 0 {
                        justifiedIconAmountRow(
                            icon: "banknote.fill",
                            iconColor: DaylightTheme.positive,
                            title: "Savings & reserve accounts",
                            value: formatted(otherLiquidAssetCents),
                            valueColor: DaylightTheme.textPrimary
                        )
                    }

                    Rectangle()
                        .fill(DaylightTheme.dividerColor)
                        .frame(height: 1)

                    justifiedAmountRow(
                        title: "Total liquid cash",
                        value: formatted(totalLiquidCashCents),
                        valueColor: DaylightTheme.positive,
                        isBold: true
                    )

                    justifiedIconAmountRow(
                        icon: "creditcard.fill",
                        iconColor: totalDebtCents > 0 ? DaylightTheme.warning : DaylightTheme.textMuted,
                        title: "Credit cards & debt",
                        value: totalDebtCents > 0 ? formatted(-totalDebtCents) : formatted(0),
                        valueColor: totalDebtCents > 0 ? DaylightTheme.warning : DaylightTheme.textSecondary
                    )

                    Rectangle()
                        .fill(DaylightTheme.dividerColor)
                        .frame(height: 1)

                    justifiedIconAmountRow(
                        icon: "equal.circle.fill",
                        iconColor: netPositionTint,
                        title: "Net liquid position",
                        value: formatted(netLiquidPositionCents),
                        valueColor: netPositionTint,
                        isBold: true,
                        amountSize: 16
                    )
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                        .fill(DaylightTheme.secondarySurface(for: colorScheme))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                        .stroke(DaylightTheme.dividerColor, lineWidth: 1)
                )
            }

            // C. Linked Accounts Breakdown
            if !activeAccounts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    sectionEyebrow("LINKED ACCOUNTS (\(activeAccounts.count))")

                    VStack(spacing: 0) {
                        ForEach(Array(activeAccounts.enumerated()), id: \.element.id) { idx, acct in
                            accountSnapshotRow(acct)
                            if idx < activeAccounts.count - 1 {
                                Rectangle()
                                    .fill(DaylightTheme.dividerColor)
                                    .frame(height: 1)
                                    .padding(.leading, 38)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                            .fill(DaylightTheme.secondarySurface(for: colorScheme))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                            .stroke(DaylightTheme.dividerColor, lineWidth: 1)
                    )
                }
            }

            // D. Footer Action CTA
            Button(action: onManageAccounts) {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.left.arrow.right.circle.fill")
                        .font(.system(size: 14, weight: .semibold))
                    Text(activeAccounts.isEmpty ? "Add Bank Account or Import Statement" : "Manage Linked Accounts & Consents")
                        .font(DaylightTypography.captionMedium.weight(.semibold))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(primaryAccent)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(
                    RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                        .fill(
                            colorScheme == .dark
                                ? DaylightTheme.Lime.primary.opacity(0.12)
                                : DaylightTheme.sageSurface(for: colorScheme)
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: DaylightTheme.Radius.sm, style: .continuous)
                        .stroke(primaryAccent.opacity(0.22), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 2)
    }

    // MARK: - Subviews & Row Helpers

    private var billReconciliationNote: String {
        if unpaidBillsCents > 0 {
            let formattedUnpaid = isAmountsHidden ? "••••••" : AustralianMoneyFormatter.format(cents: unpaidBillsCents)
            return "Safe-to-Spend protects \(formattedUnpaid) for unpaid bills in this cycle so you don't accidentally spend committed cash."
        } else {
            return "All confirmed bills for this pay cycle are settled. Remaining funds follow your daily Safe-to-Spend pace."
        }
    }

    private var liquidityProportionBar: some View {
        let assets = Double(max(0, totalLiquidCashCents))
        let debt = Double(max(0, totalDebtCents))
        let total = max(1.0, assets + debt)
        let assetRatio = assets / total

        return GeometryReader { geo in
            HStack(spacing: 2) {
                if assets > 0 {
                    Capsule()
                        .fill(DaylightTheme.positive)
                        .frame(width: max(6, (geo.size.width - (debt > 0 ? 2 : 0)) * assetRatio))
                }
                if debt > 0 {
                    Capsule()
                        .fill(DaylightTheme.warning)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: 6)
        .background(
            Capsule()
                .fill(DaylightTheme.dividerColor)
        )
        .accessibilityHidden(true)
    }

    private func sectionEyebrow(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(DaylightTheme.textMuted)
            .tracking(0.7)
    }

    private func justifiedAmountRow(
        title: String,
        value: String,
        valueColor: Color,
        isBold: Bool = false
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(isBold ? DaylightTypography.subheadlineMedium.weight(.semibold) : DaylightTypography.caption)
                .foregroundStyle(isBold ? DaylightTheme.textPrimary : DaylightTheme.textSecondary)

            Spacer(minLength: 8)

            Text(value)
                .font(DaylightTypography.financialAmount(size: isBold ? 15 : 14, weight: isBold ? .bold : .semibold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func justifiedIconAmountRow(
        icon: String,
        iconColor: Color,
        title: String,
        value: String,
        valueColor: Color,
        isBold: Bool = false,
        amountSize: CGFloat = 14
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 16, alignment: .center)

                Text(title)
                    .font(isBold ? DaylightTypography.subheadlineMedium.weight(.semibold) : DaylightTypography.caption)
                    .foregroundStyle(isBold ? DaylightTheme.textPrimary : DaylightTheme.textSecondary)
            }

            Spacer(minLength: 8)

            Text(value)
                .font(DaylightTypography.financialAmount(size: amountSize, weight: isBold ? .bold : .semibold))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private func accountSnapshotRow(_ acct: FinancialAccount) -> some View {
        let isLiability = !acct.accountType.isAssetAccount
        let displayCents = isLiability ? acct.currentBalanceCents : acct.availableBalanceCents
        let balanceColor: Color = isLiability
            ? (displayCents < 0 ? DaylightTheme.warning : DaylightTheme.textPrimary)
            : DaylightTheme.textPrimary

        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: acct.accountType.symbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isLiability ? DaylightTheme.warning : primaryAccent)
                .frame(width: 28, height: 28)
                .background(
                    Circle()
                        .fill(
                            (isLiability ? DaylightTheme.warning : primaryAccent)
                                .opacity(colorScheme == .dark ? 0.16 : 0.11)
                        )
                )

            VStack(alignment: .leading, spacing: 1) {
                Text(acct.nickname)
                    .font(DaylightTypography.captionMedium.weight(.semibold))
                    .foregroundStyle(DaylightTheme.textPrimary)
                    .lineLimit(1)

                Text("\(acct.institutionName) • \(acct.maskedAccountNumber)")
                    .font(DaylightTypography.finePrint)
                    .foregroundStyle(DaylightTheme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 1) {
                Text(formatted(displayCents))
                    .font(DaylightTypography.financialAmount(size: 14, weight: .semibold))
                    .foregroundStyle(balanceColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(accountRoleBadgeText(for: acct))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(acct.includeInSafeToSpendCash ? primaryAccent : DaylightTheme.textMuted)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 8)
    }

    private func accountRoleBadgeText(for acct: FinancialAccount) -> String {
        if acct.accountType == .creditCard || !acct.accountType.isAssetAccount {
            return acct.currentBalanceCents < 0 ? "Owing" : "Settled"
        }
        return acct.includeInSafeToSpendCash ? "In Safe-to-Spend" : "Protected Savings"
    }
}
