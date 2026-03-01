# Monni (MVP)

iOS offline-first expense tracker scaffolded from the product spec.

## Stack
- SwiftUI
- MVVM
- SwiftData (iOS 17+)
- Swift Charts

## Structure
- `Monni/App`: app entrypoint
- `Monni/Models`: SwiftData models
- `Monni/Services`: transaction, analytics, recurring, seed
- `Monni/ViewModels`: Home/Add/Insights view models
- `Monni/Views`: Home, Insights, Settings, shared components

## MVP coverage
- Home: month total, month variation, category donut, last 10 transactions, delete/edit
- Add flow: full-screen fast entry with amount autofocus, category/date/note, optional recurrence
- Insights: monthly, weekly, trend charts
- Settings: category management, CSV export, reset, FaceID + haptics toggles
- Recurring generation at app launch (weekly/monthly)

## Notes
No Xcode project file is included in this scaffold. Create an iOS app target in Xcode and add the `Monni/**/*.swift` files.
