import WidgetKit
import SwiftUI

@main
struct EksilikWidgetBundle: WidgetBundle {
    var body: some Widget {
        EksilikWidget()
        EksilikTabsWidget()
        EksilikDebeWidget()
        EksilikHistoryWidget()
        EksilikRandomWidget()
        EksilikReadingListWidget()
        EksilikPulseWidget()
        EksilikLockWidget()
        EksilikQuickAccessWidget()
    }
}
