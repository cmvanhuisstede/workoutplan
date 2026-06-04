//
//  workoutplanApp.swift
//  workoutplan
//
//  Created by Casper van Huisstede on 06/02/2026.
//

import SwiftUI

@main
struct workoutplanApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                ContentView()
                    .tabItem {
                        Label("Workouts", systemImage: "figure.strengthtraining.traditional")
                    }

                IntervalView()
                    .tabItem {
                        Label("Timer", systemImage: "timer")
                    }
            }
        }
    }
}
