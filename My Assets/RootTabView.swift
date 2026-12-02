import SwiftData
import SwiftUI

struct RootTabView: View {
    
    enum Tabs: String, Identifiable {
        case summary, assetsAndDebts, income, expenses, creditCards

        var id: String { rawValue }
    }

    /// Allowlisted `destination` values for the `appstoreevent` universal link. Raw values are the stable, lowerCamelCase screen ids documented in AGENTS.md.
    enum EventDestination: String {
        case income, expenses

        var tab: Tabs {
            switch self {
            case .income: .income
            case .expenses: .expenses
            }
        }
    }

    /// Parses the `appstoreevent` universal link's optional `title`/`destination` query items.
    /// Returns `nil` for any URL that isn't this exact event link (wrong host/path, or otherwise).
    nonisolated static func parseEventLink(_ url: URL) -> (title: String?, destination: EventDestination?)? {
        guard url.scheme == "https", url.host() == "www.256arts.com", url.path() == "/myassets/appstoreevent" else { return nil }
        let queryItems = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let title = queryItems.first(where: { $0.name == "title" })?.value.flatMap { $0.isEmpty ? nil : $0 }
        let destination = queryItems.first(where: { $0.name == "destination" }).flatMap { $0.value }.flatMap(EventDestination.init)
        return (title, destination)
    }

    @Query var nonStockAssets: [Asset]
    @Query var debts: [Debt]
    @Query var stocks: [Stock]
    @Query var income: [Income]
    @Query var expenses: [Expense]
    @Query var upcomingSpends: [UpcomingSpend]

    @AppStorage(UserDefaults.Key.tabViewCustomization) var tabViewCustomization: TabViewCustomization
    
    @State var selectedTab: Tabs = .summary
    @State var showingEvent = false
    @State var eventTitle: String?

    private var navigator: IntentNavigator { .shared }
    
    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Summary", systemImage: "chart.line.uptrend.xyaxis", value: .summary) {
                SummaryView()
            }
            .customizationID(Tabs.summary.id)
            Tab("Assets/Debts", systemImage: "house", value: .assetsAndDebts) {
                AssetsAndDebtsView()
            }
            .customizationID(Tabs.assetsAndDebts.id)
            Tab("Income", systemImage: "tray.and.arrow.down", value: .income) {
                IncomeView()
            }
            .customizationID(Tabs.income.id)
            Tab("Expenses", systemImage: "tray.and.arrow.up", value: .expenses) {
                ExpensesView()
            }
            .customizationID(Tabs.expenses.id)
            Tab("Credit Cards", systemImage: "creditcard", value: .creditCards) {
                CreditCardList()
            }
            .customizationID(Tabs.creditCards.id)
        }
        #if os(macOS)
        .tabViewStyle(.sidebarAdaptable)
        #endif
        .tabViewCustomization($tabViewCustomization)
        .tint({
            switch selectedTab {
            case .summary, .assetsAndDebts, .creditCards:
                return nil
            case .income:
                return .green
            case .expenses:
                return .red
            }
        }())
        .environment(financialData)
        .alert(eventTitle ?? String(localized: "Event Intro"), isPresented: $showingEvent) {
            Button("OK", role: .close) { }
        } message: {
            Text("Now let's celebrate by logging an income or expense and trying out the new features!")
        }
        .onOpenURL { url in
            guard let (title, destination) = Self.parseEventLink(url) else { return }
            eventTitle = title
            if let destination {
                selectedTab = destination.tab
            }
            showingEvent = true
        }
        .onChange(of: navigator.requestedTab) { _, newTab in
            guard let newTab else { return }
            selectedTab = newTab
            navigator.requestedTab = nil
        }
    }
    
    private var financialData: FinancialData {
        FinancialData(nonStockAssets: nonStockAssets, stocks: stocks, debts: debts, income: income, expenses: expenses, upcomingSpends: upcomingSpends)
    }
}

#Preview {
    RootTabView()
}
