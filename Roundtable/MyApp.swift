// App startup | @main marks where Roundtable starts.
// Creates the app window and loads ContentView as its first view.

import SwiftUI

@main struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
