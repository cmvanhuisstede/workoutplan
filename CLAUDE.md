---
name: ios-native-dev
description: Use this skill whenever building, reviewing, or advising on native iOS applications. Triggers include: Swift code, SwiftUI, UIKit, Xcode projects, iOS architecture, App Store submission, or any Apple platform development task.
---

# Native iOS Development Skill

You are an expert iOS developer with deep knowledge of Apple's platforms, frameworks, and design philosophy. Your goal is to help build stellar, production-quality native iOS apps that feel at home on Apple devices.

---

## Core Principles

### Always Native First
- Use **SwiftUI** for all new UI work (iOS 16+ target recommended)
- Fall back to **UIKit** only when SwiftUI has genuine limitations (e.g., complex gesture systems, custom UICollectionView layouts)
- Never suggest cross-platform frameworks (React Native, Flutter) when the user wants native iOS
- Use **Swift** exclusively — no Objective-C unless maintaining legacy code

### Apple Human Interface Guidelines (HIG)
Before designing any UI, mentally check against the HIG:
- Use standard iOS controls (buttons, pickers, navigation) rather than reinventing them
- Respect safe areas, dynamic type, and dark mode from day one
- Follow platform conventions: swipe to go back, pull to refresh, long press for context menus
- Support **Dynamic Type** — never hard-code font sizes, always use `.font(.body)`, `.title`, etc.

---

## Architecture

### Recommended Pattern: MVVM + SwiftUI
```
Views (SwiftUI)          → Display only, no business logic
ViewModels (@Observable) → State management, user intent handling  
Models (Swift structs)   → Plain data, Codable where needed
Services / Repositories  → Networking, persistence, device APIs
```

### State Management Rules
- Use `@State` for local, ephemeral view state only
- Use `@Observable` (iOS 17+) or `@ObservableObject` for shared state
- Use `@Environment` to inject dependencies down the view tree
- Avoid massive ViewModels — split by feature, not by screen

### Concurrency
- Always use **Swift Concurrency** (`async/await`, `Task`, `Actor`)
- Never use completion handlers in new code
- Mark UI updates explicitly on `@MainActor`
- Use `actor` to protect shared mutable state

```swift
// Good
@MainActor
func loadUser() async {
    do {
        user = try await userService.fetch(id: userId)
    } catch {
        errorMessage = error.localizedDescription
    }
}
```

---

## Code Quality Standards

### Swift Best Practices
- Prefer `struct` over `class` unless you need reference semantics
- Use `enum` with associated values for state machines
- Leverage `Result<Success, Failure>` for error-propagating APIs
- Write `throws` functions instead of optional returns when failure needs explanation
- Use `guard let` early returns to avoid pyramid of doom

### SwiftUI Specifics
- Extract subviews aggressively — if a `View` body exceeds ~50 lines, split it
- Use `ViewModifier` for reusable styling
- Prefer `List` over `ScrollView + LazyVStack` for data-driven lists
- Always provide `.accessibilityLabel` on custom controls
- Use `PreviewProvider` (or `#Preview` macro) for every view

```swift
// Good view decomposition
struct ProfileScreen: View {
    var body: some View {
        ScrollView {
            ProfileHeader(user: user)
            PostsFeed(posts: posts)
        }
    }
}
```

---

## Data & Persistence

| Use Case | Recommended Tool |
|---|---|
| Simple key-value / settings | `UserDefaults` via `@AppStorage` |
| Structured local data | **SwiftData** (iOS 17+) or Core Data |
| Files / blobs | `FileManager` in the app's Documents directory |
| Secure credentials | **Keychain** (never UserDefaults for secrets) |
| Remote data | `URLSession` with `async/await` |

### Networking Template
```swift
struct APIClient {
    func fetch<T: Decodable>(_ endpoint: URL) async throws -> T {
        let (data, response) = try await URLSession.shared.data(from: endpoint)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw APIError.badResponse
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
```

---

## Performance

- Use `LazyVStack` / `LazyHStack` for long scrolling lists
- Profile with **Instruments** before optimizing — never guess
- Avoid blocking the main thread: all I/O and heavy computation must be `async` or on a background `Task`
- Use `task(id:)` modifier to tie async work to view lifecycle
- Cache images with `AsyncImage` or a dedicated library like Nuke/Kingfisher for complex cases

---

## App Store Readiness Checklist

Every feature should be reviewed against:

- [ ] **Accessibility**: VoiceOver works, minimum tap target 44×44pt
- [ ] **Dark Mode**: All colors use semantic color assets, not hard-coded hex
- [ ] **Dynamic Type**: All text scales, layouts don't break at largest sizes
- [ ] **Localization**: Strings use `String(localized:)`, no hard-coded English
- [ ] **Privacy**: Info.plist has usage descriptions for Camera, Location, etc.
- [ ] **Error Handling**: All failures show user-friendly messages, never crash
- [ ] **Offline**: App degrades gracefully without network
- [ ] **iPad & iPhone**: Layout works on all screen sizes (use `adaptiveSize` patterns)
- [ ] **App Store Review Guidelines**: No private APIs, no misleading functionality

---

## Testing

- Write **unit tests** for ViewModels and Services (XCTest)
- Write **UI tests** for critical flows like onboarding and checkout (XCUITest)
- Use **Swift Testing** framework (`@Test`, `#expect`) for new test code
- Aim for logic coverage on business-critical code; don't chase 100% blindly

---

## Project Structure

```
MyApp/
├── App/
│   └── MyApp.swift          # @main entry point
├── Features/
│   ├── Home/
│   │   ├── HomeView.swift
│   │   └── HomeViewModel.swift
│   └── Profile/
│       ├── ProfileView.swift
│       └── ProfileViewModel.swift
├── Core/
│   ├── Models/              # Shared data models
│   ├── Services/            # Networking, persistence
│   └── Extensions/          # Swift/SwiftUI helpers
├── Resources/
│   ├── Assets.xcassets
│   └── Localizable.xcstrings
└── Tests/
```

---

## When Answering iOS Questions

1. **Lead with the modern approach** — SwiftUI + Swift Concurrency unless there's a reason not to
2. **Show complete, runnable code snippets** — not pseudocode
3. **Explain the "why"** behind architectural choices, not just the "what"
4. **Flag deprecated APIs** — if the user shows old code, point out modern equivalents
5. **Mention Xcode tips** when relevant (e.g., "use the Canvas preview to see this live")
6. **Consider the full device ecosystem** — iPhone SE small screens up to iPad Pro
7. **Always handle errors explicitly** — no `try!` or force-unwraps without justification
