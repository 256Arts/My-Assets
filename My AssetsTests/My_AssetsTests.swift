import Foundation
import SwiftData
import Testing
@testable import My_Assets

@Test
func testAsset() {
    var asset = Asset()
    asset.currentValue = 1000
    asset.annualInterestFraction = 0.12
    
    #expect(asset.currentValue.rounded() == 1000)
    // Default compoundFrequency is .none (compounds once per year): 1000 × 1.12 = 1120.
    #expect(asset.currentValue(at: .init(timeIntervalSinceNow: .year)).rounded() == 1120)
    #expect(asset.monthlyEarnings.rounded() == 10)
}

@Test
func testAssetDepreciation() {
    // Negative interest models depreciation: a $30,000 car losing 20%/yr.
    var asset = Asset()
    asset.currentValue = 30_000
    asset.annualInterestFraction = -0.20

    #expect(asset.currentValue.rounded() == 30_000)
    // Default compoundFrequency .none compounds once per year: 30,000 × 0.80 = 24,000.
    #expect(asset.currentValue(at: .init(timeIntervalSinceNow: .year)).rounded() == 24_000)
    // A depreciating asset earns negative "income", so the app generates none for it.
    #expect(asset.monthlyEarnings < 0)
}

@Test
func testStockAssetValueUsesQuantity() {
    // A holding of 10 shares at $150 is worth $1,500 in net worth — not $150 (one share).
    // Regression guard for the `price ?? 0 * quantity` precedence bug, where `*` bound
    // tighter than `??` so a non-nil price ignored quantity entirely.
    let stock = Stock(symbol: "AAPL", quantity: 10)
    stock.price = 150
    let asset = Asset(stock: stock)

    #expect(asset.currentValue.rounded() == 1_500)
}

@Test
func testDebt() {
    var debt = Debt()
    debt.currentValue = 1200
    debt.annualInterestFraction = 0.12
    debt.paymentAmount = 100
    
    #expect(debt.currentValue.rounded() == 1200)
    #expect(debt.currentValue(at: .init(timeIntervalSinceNow: .month)).rounded() == 1112)
    #expect(debt.currentValue(at: .init(timeIntervalSinceNow: .year)).rounded() == 84)
    #expect(debt.currentValue(at: .init(timeIntervalSinceNow: .year * 10)).rounded() == 0)
}

@Test
func testDebt2() {
    var debt = Debt()
    debt.currentValue = 1000
    debt.annualInterestFraction = 0.02
    debt.paymentAmount = 25
    
    #expect(debt.currentValue.rounded() == 1000)
    #expect(debt.currentValue(at: .init(timeIntervalSinceNow: .month)).rounded() == 977)
    #expect(debt.currentValue(at: .init(timeIntervalSinceNow: .year)).rounded() == 717)
    #expect(debt.currentValue(at: .init(timeIntervalSinceNow: .year * 10)).rounded() == 0)
}

@Test
func testEventLinkBareURL() throws {
    let url = URL(string: "https://www.256arts.com/myassets/appstoreevent")!
    let result = try #require(RootTabView.parseEventLink(url))
    #expect(result.title == nil)
    #expect(result.destination == nil)
}

@Test
func testEventLinkTitleAndDestination() {
    let url = URL(string: "https://www.256arts.com/myassets/appstoreevent?title=Welcome%20Back&destination=income")!
    let result = RootTabView.parseEventLink(url)
    #expect(result?.title == "Welcome Back")
    #expect(result?.destination == .income)
}

@Test
func testEventLinkUnknownDestinationIgnored() {
    let url = URL(string: "https://www.256arts.com/myassets/appstoreevent?destination=wishlist")!
    let result = RootTabView.parseEventLink(url)
    #expect(result?.destination == nil)
}

@Test
func testEventLinkDuplicateParamsUsesFirst() {
    let url = URL(string: "https://www.256arts.com/myassets/appstoreevent?title=First&title=Second&destination=income&destination=expenses")!
    let result = RootTabView.parseEventLink(url)
    #expect(result?.title == "First")
    #expect(result?.destination == .income)
}

@Test
func testEventLinkWrongHostIgnored() {
    let url = URL(string: "https://evil.example.com/myassets/appstoreevent?destination=income")!
    #expect(RootTabView.parseEventLink(url) == nil)
}

@Test
func testEventLinkWrongPathIgnored() {
    let url = URL(string: "https://www.256arts.com/myassets/appstoreevent/extra?destination=income")!
    #expect(RootTabView.parseEventLink(url) == nil)
}

@Test
func testLiveOffTime() {
    let insights = InsightsGenerator(data: FinancialData(nonStockAssets: [Asset(value: 1_000)], stocks: [], debts: [], income: [], expenses: [Expense(baseAmount: 100)], upcomingSpends: []))
    
    #expect(insights.liveOffMonths == 10)
}

@Test
func testInsightsTolerateNilSyncedFields() {
    // CloudKit can deliver records with nil fields; insights must not crash or return NaN.
    let asset = Asset(value: 1_000)
    asset.isLiquid = nil
    let debt = Debt(value: 500)
    let income = Income(name: "", symbol: .defaultSymbol, isLiquid: true, amount: 100, isPassive: true)
    income.isLiquid = nil
    income.isPassive = nil
    let data = FinancialData(nonStockAssets: [asset], stocks: [], debts: [debt], income: [income], expenses: [Expense(baseAmount: 100)], upcomingSpends: [])
    let insights = InsightsGenerator(data: data)

    #expect(insights.avgAnnualAssetsInterest.isFinite)
    _ = insights.requiredBalanceToLiveOffString
    _ = insights.generate()

    let empty = InsightsGenerator(data: FinancialData(nonStockAssets: [], stocks: [], debts: [debt], income: [], expenses: [], upcomingSpends: []))
    #expect(empty.avgAnnualAssetsInterest == 0)
}

@Test
func testAvgAnnualNetWorthInterest() {
    // Asset earns 10% on $2,000 (+$200/yr); debt accrues 5% on $1,000 (−$50/yr).
    // Weighted average over a $1,000 natural net worth = ($200 − $50) / $1,000 = 15%.
    // Regression guard: debt interest must be weighted by the debt's value, not used raw.
    let asset = Asset(value: 2_000, annualInterestFraction: 0.10)
    let debt = Debt(value: 1_000)
    debt.annualInterestFraction = 0.05
    let data = FinancialData(nonStockAssets: [asset], stocks: [], debts: [debt], income: [], expenses: [], upcomingSpends: [])

    #expect((data.avgAnnualNetWorthInterest * 100).rounded() == 15)
}

@Test
func testNetWorthProjectionWithZeroInterest() {
    // A $1,000 cash asset at 0% interest, plus $100/mo net income and no expenses.
    // With a zero weighted-average interest rate the annuity formula's `/r` term is
    // a 0/0 singularity; the projection must fall back to simple (uncompounded) growth
    // instead of producing NaN. After one year: $1,000 + $100 × 12 = $2,200.
    let asset = Asset(value: 1_000, annualInterestFraction: 0)
    let income = Income(name: "Salary", symbol: .banknote, isLiquid: true, amount: 100, isPassive: false)
    let data = FinancialData(nonStockAssets: [asset], stocks: [], debts: [], income: [income], expenses: [], upcomingSpends: [])

    #expect(data.avgAnnualNetWorthInterest.isZero)
    let projected = data.netWorth(at: .init(timeIntervalSinceNow: .year), type: .working)
    #expect(projected.isNaN == false)
    #expect(projected.rounded() == 2_200)
}

@Test
func testSavingsCompoundAtAssetYieldNotROE() {
    // $200k liquid assets @ 5%, $150k debt @ 0% with no payments (stays flat).
    // Net worth = $50k, so return on equity is amplified by leverage:
    //   net interest $10k / $50k net worth = 20% ROE.
    // But newly saved cash earns the asset yield, not ROE:
    //   $10k / $200k assets = 5%.
    let asset = Asset(value: 200_000, annualInterestFraction: 0.05)
    let debt = Debt(value: 150_000, paymentAmount: 0)
    debt.annualInterestFraction = 0
    let income = Income(name: "Salary", symbol: .banknote, isLiquid: true, amount: 2_000, isPassive: false)
    let data = FinancialData(nonStockAssets: [asset], stocks: [], debts: [debt], income: [income], expenses: [], upcomingSpends: [])

    #expect((data.avgAnnualNetWorthInterest * 100).rounded() == 20) // leveraged ROE (headline)
    #expect((data.avgAnnualSavingsInterest * 100).rounded() == 5)   // un-leveraged asset yield

    // One-year projection: assets 200k → 210k, debt flat at 150k, plus a $2,000/mo
    // savings annuity compounded at 5% (≈ $24,557). Net worth ≈ $84,557.
    // If savings wrongly compounded at the 20% ROE the annuity would be ≈ $26,326,
    // pushing net worth to ≈ $86,326 — the "YoY net is too high" bug.
    let projected = data.netWorth(at: .init(timeIntervalSinceNow: .year), type: .working)
    #expect(abs(projected - 84_557) < 2)
}

@Test
func testSavingsInterestBlendsAllAssets() {
    // Birds-eye savings yield weights across ALL assets, including illiquid ones:
    // liquid $200k @ 5% plus an illiquid home $100k @ 3%.
    //   (0.05 × 200k + 0.03 × 100k) / 300k = $13k / $300k ≈ 4.33%.
    // A liquid-only weighting would instead give 5%.
    let liquid = Asset(value: 200_000, annualInterestFraction: 0.05)
    let home = Asset(value: 100_000, annualInterestFraction: 0.03)
    home.isLiquid = false
    let data = FinancialData(nonStockAssets: [liquid, home], stocks: [], debts: [], income: [], expenses: [], upcomingSpends: [])

    #expect((data.avgAnnualSavingsInterest * 1_000).rounded() == 43) // 4.33%, not 5%
}

@Test
func testWorldStats() {
    // Query at the 2023 base year so no inflation projection is applied and the raw reference data is returned.
    let dataYear = Calendar.current.date(from: DateComponents(year: 2023))!
    let worldStats = WorldFinanceStats.usHouseholdNetWorthPercentiles(at: dataYear)

    #expect(worldStats[0] == .init(percentile: 0.01, money: -76_000))
    #expect(worldStats[5] == .init(percentile: 0.50, money: 192_000))
    #expect(worldStats[10] == .init(percentile: 0.99, money: 13_600_000))
}

@Test
func testAdjustForInflation() {
    // Real value = nominal / (1 + i)^t: $1,000 ten years out at 3% is $744, not $737 from × (1 − i)^t.
    let tenYearsOut = Date(timeIntervalSinceNow: 10 * .year)
    #expect(WorldFinanceStats.adjustForInflation(value: 1_000, in: tenYearsOut).rounded() == 744)
    #expect(WorldFinanceStats.adjustForInflation(value: 1_000, in: .now).rounded() == 1_000)
}

@Test
func testNetWorthPercentile() {
    let insights = InsightsGenerator(data: FinancialData(nonStockAssets: [], stocks: [], debts: [], income: [], expenses: [], upcomingSpends: []))
    // Evaluate against the 2023 base-year brackets (no inflation projection); values picked at bracket boundaries.
    let dataYear = Calendar.current.date(from: DateComponents(year: 2023))!
    let usa = Locale(identifier: "en_US")

    #expect(((insights.netWorthPercentile(householdNetWorth: -1_000_000, at: dataYear, locale: usa) ?? 0) * 100).rounded() == 0)
    #expect(((insights.netWorthPercentile(householdNetWorth: -76_000, at: dataYear, locale: usa) ?? 0) * 100).rounded() == 1)
    #expect(((insights.netWorthPercentile(householdNetWorth: 400, at: dataYear, locale: usa) ?? 0) * 100).rounded() == 10)
    #expect(((insights.netWorthPercentile(householdNetWorth: 192_000, at: dataYear, locale: usa) ?? 0) * 100).rounded() == 50)
    #expect(((insights.netWorthPercentile(householdNetWorth: 252_000, at: dataYear, locale: usa) ?? 0) * 100).rounded() == 55)
    #expect(((insights.netWorthPercentile(householdNetWorth: 13_600_000, at: dataYear, locale: usa) ?? 0) * 100).rounded() == 99)
}

@Test
func testUpcomingSpendBendsNetWorth() {
    // A $100k cash asset at 0% and a one-off $20k purchase a year out. Two years out
    // the purchase has happened, so projected net worth is $100k − $20k = $80k. The
    // spend must not touch present-day net worth, and .natural (assets on autopilot,
    // no human spending) must ignore it entirely.
    let asset = Asset(value: 100_000, annualInterestFraction: 0)
    let spend = UpcomingSpend(name: "New Car", cost: 20_000, date: Date(timeIntervalSinceNow: .year))
    let data = FinancialData(nonStockAssets: [asset], stocks: [], debts: [], income: [], expenses: [], upcomingSpends: [spend])

    #expect(data.netWorth(at: .now, type: .working).rounded() == 100_000)
    #expect(data.netWorth(at: .init(timeIntervalSinceNow: 2 * .year), type: .working).rounded() == 80_000)
    #expect(data.netWorth(at: .init(timeIntervalSinceNow: 2 * .year), type: .natural).rounded() == 100_000)
}

@Test
func testRepeatingUpcomingSpendSubtractsEveryOccurrence() {
    // $10k every 2 years, first purchase a year out. Occurrences at +1y, +3y, +5y all
    // fall on or before the five-year mark, so $30k has been spent by then. Dates are
    // built with the calendar (matching the stepping loop) rather than TimeInterval.year.
    let calendar = Calendar.autoupdatingCurrent
    let start = calendar.date(byAdding: .year, value: 1, to: .now)!
    let spend = UpcomingSpend(name: "New Car", cost: 10_000, date: start, repeatYears: 2)

    let fiveYearsAndADay = calendar.date(byAdding: .day, value: 1, to: calendar.date(byAdding: .year, value: 5, to: .now)!)!
    #expect(spend.totalCost(upTo: fiveYearsAndADay) == 30_000)

    let asset = Asset(value: 100_000, annualInterestFraction: 0)
    let data = FinancialData(nonStockAssets: [asset], stocks: [], debts: [], income: [], expenses: [], upcomingSpends: [spend])
    let fiveYears = calendar.date(byAdding: .year, value: 5, to: .now)!
    #expect(data.netWorth(at: fiveYears, type: .working).rounded() == 70_000)
}

@Test
func testPastUpcomingSpendIgnoredAndNextDateSteps() {
    // A purchase dated a year ago contributes nothing to future projections. A one-shot
    // keeps reporting its (past) date for the cash-flow timeline, but a repeating one
    // steps its next transaction date into the future.
    let past = Date(timeIntervalSinceNow: -.year)
    let oneShot = UpcomingSpend(name: "Old Car", cost: 5_000, date: past)
    #expect(oneShot.totalCost(upTo: Date(timeIntervalSinceNow: 5 * .year)) == 0)
    #expect(oneShot.nextTransactionDate == past)

    let repeating = UpcomingSpend(name: "New Car", cost: 5_000, date: past, repeatYears: 2)
    #expect(repeating.nextTransactionDate! > .now)
}

@Test
func testStockReturnRateSign() {
    // A stock that went 100 → 110 over a year returned +10%/yr, not ≈ -9%.
    // Regression guard for the inverted `prevPrice / price` ratio.
    let rising = Stock(symbol: "AAPL", quantity: 1)
    rising.price = 110
    rising.prevPrice = 100
    rising.prevDate = Date(timeIntervalSinceNow: -.year)
    #expect(abs(rising.annualInterestFraction! - 0.10) < 0.0001)

    let falling = Stock(symbol: "AAPL", quantity: 1)
    falling.price = 90
    falling.prevPrice = 100
    falling.prevDate = Date(timeIntervalSinceNow: -.year)
    #expect(abs(falling.annualInterestFraction! + 0.10) < 0.0001)
}

@Test
func testAlphaVantageRateLimitThrows() {
    for key in ["Note", "Information"] {
        let data = Data("{\"\(key)\": \"Thank you for using Alpha Vantage! Our standard API rate limit is 25 requests per day.\"}".utf8)
        #expect {
            try AlphaVantage.parseMonthlyCloses(data: data, timeSeriesKey: "Monthly Time Series", closeKey: "4. close")
        } throws: { error in
            if case AlphaVantage.QueryError.rateLimited = error { true } else { false }
        }
    }
}

@Test
func testAlphaVantageParsesMonthlyCloses() throws {
    let data = Data("""
    {
        "Meta Data": {"2. Symbol": "AAPL"},
        "Monthly Time Series": {
            "2026-09-25": {"4. close": "250.00"},
            "2025-09-30": {"4. close": "200.00"}
        }
    }
    """.utf8)
    let now = try #require(ISO8601DateFormatter().date(from: "2026-09-26T12:00:00Z"))
    let result = try AlphaVantage.parseMonthlyCloses(data: data, timeSeriesKey: "Monthly Time Series", closeKey: "4. close", now: now)
    #expect(result.price == 250)
    #expect(result.prevPrice == 200)
    #expect(result.prevDate == ISO8601DateFormatter().date(from: "2025-09-30T00:00:00Z"))
}

@Test
func testAlphaVantageMissingTimeSeriesThrows() {
    #expect(throws: AlphaVantage.QueryError.self) {
        try AlphaVantage.parseMonthlyCloses(data: Data("{}".utf8), timeSeriesKey: "Monthly Time Series", closeKey: "4. close")
    }
}

@Test
func testRetirementDate() {
    #expect(InsightsGenerator.retirementDate(birthdayTimeSinceReference: 0, retirementAge: 65) == nil)
    
    let birthday = Calendar.current.date(from: DateComponents(year: 1990, month: 6, day: 15))!
    let retirement = InsightsGenerator.retirementDate(birthdayTimeSinceReference: birthday.timeIntervalSinceReferenceDate, retirementAge: 45)!
    #expect(Calendar.current.dateComponents([.year, .month, .day], from: retirement) == DateComponents(year: 2035, month: 6, day: 15))
}

@Test
func testNilInterestKeepsNetWorthFinite() {
    // A partially-synced CloudKit record can arrive with nil interest fields;
    // it should count at its last value instead of turning net worth into NaN.
    let asset = Asset(value: 1_000)
    asset.annualInterestFraction = nil
    asset.compoundFrequency = nil
    let debt = Debt(value: 400)
    debt.annualInterestFraction = nil
    debt.paymentAmount = nil
    let data = FinancialData(nonStockAssets: [asset], stocks: [], debts: [debt], income: [], expenses: [], upcomingSpends: [])

    #expect(asset.currentValue.rounded() == 1_000)
    #expect(debt.currentValue.rounded() == 400)
    #expect(data.netWorth(at: .now, type: .working).isFinite)
    #expect(data.netWorth(at: .init(timeIntervalSinceNow: .year), type: .working).isFinite)
}

// MARK: - Credit card spending categories

@Test
func testCreditCardWithoutCategoriesKeepsBaseRate() {
    let card = CreditCard(cardFee: 0, pointsPerDollar: 2, pointValue: 0.01, monthlySpend: 1000)

    #expect(card.totalMonthlySpend == 1000)
    #expect(card.blendedPointsPerDollar == 2)
    // $1,000 × 12 months × 2 pts/$ × $0.01 = $240 a year.
    #expect(card.monthlyRewardsEarned == 240)
}

@Test
func testCreditCardCategoriesEarnTheirOwnRates() {
    let card = CreditCard(cardFee: 0, pointsPerDollar: 1, pointValue: 0.01, monthlySpend: 500)
    card.spendingCategories = [
        SpendingCategory(name: "Dining", monthlySpend: 300, pointsPerDollar: 4),
        SpendingCategory(name: "Groceries", monthlySpend: 200, pointsPerDollar: 3),
    ]

    #expect(card.totalMonthlySpend == 1000)
    // 500×1 + 300×4 + 200×3 = 2,300 points a month.
    #expect(card.monthlyPoints == 2300)
    #expect(card.blendedPointsPerDollar == 2.3)
    #expect(abs(card.monthlyRewardsEarned! - 276) < 0.0001)
    #expect(card.sortedSpendingCategories.map(\.name) == ["Dining", "Groceries"])
}

@Test
func testCreditCardCategoryEqualsSameRateOnBase() {
    // Moving spend into a category at the same rate must not change the result.
    let flat = CreditCard(cardFee: 50, pointsPerDollar: 2, pointValue: 0.01, monthlySpend: 1000)
    let split = CreditCard(cardFee: 50, pointsPerDollar: 2, pointValue: 0.01, monthlySpend: 600)
    split.spendingCategories = [SpendingCategory(name: "Dining", monthlySpend: 400, pointsPerDollar: 2)]

    let flatRate = flat.rewardsRate(avgAnnualBalanceInterest: 0.04)!
    let splitRate = split.rewardsRate(avgAnnualBalanceInterest: 0.04)!
    #expect(abs(flatRate - splitRate) < 0.0000001)
}

@Test
func testCreditCardWithNoSpendHasNoRewardsRate() {
    let card = CreditCard(monthlySpend: 0)
    #expect(card.rewardsRate(avgAnnualBalanceInterest: 0.04) == nil)
}

@MainActor
@Test
func testSpendingCategoryPersistence() throws {
    let config = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: CreditCard.self, SpendingCategory.self, configurations: config)
    let context = container.mainContext

    // New card flow: the category is attached before the card is inserted.
    let card = CreditCard(name: "New")
    card.spendingCategories = [SpendingCategory(name: "Dining")]
    context.insert(card)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<SpendingCategory>()) == 1)

    // Existing card flow: the category is attached after the card is inserted.
    card.spendingCategories = (card.spendingCategories ?? []) + [SpendingCategory(name: "Groceries")]
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<SpendingCategory>()) == 2)

    // Deleting the card removes its categories.
    context.delete(card)
    try context.save()
    #expect(try context.fetchCount(FetchDescriptor<SpendingCategory>()) == 0)
}
