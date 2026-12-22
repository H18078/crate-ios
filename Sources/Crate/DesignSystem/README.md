# crate Design System

All crate screens read their colours, type, spacing, radii and motion from
`Theme`, and the free SwiftPieces components are styled from the same
semantic tokens.

## Structure

- `Tokens/Theme.swift` — semantic colour roles, typography, spacing, corner
  radii, motion and the `theme` environment value.
- `Tokens/ComponentStyles.swift` — bridges `Theme` to the public
  `Style` types of the installed SwiftPieces components.
- `Components/` — 19 free SwiftPieces component files (`Glass`, `Controls`,
  `Feedback`, `Inputs`, `Lists`, `Navigation`, `Sheets`) together with the
  app's own `Backdrop.swift`, `Buttons.swift` and `Surfaces.swift` primitives.

`swiftpieces.json` points the SwiftPieces CLI at `Components/`, so installing
another free piece with `npx swiftpieces add <id>` puts it here. Keep the
license header on every installed SwiftPieces file.

## Using the tokens

```swift
struct ExampleRow: View {
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: theme.space.md) {
            Text("Memory")
                .font(theme.type.body)
                .foregroundStyle(theme.color.textPrimary)
            Spacer()
            Text("6 GB")
                .font(theme.type.body)
                .foregroundStyle(theme.color.textSecondary)
        }
        .padding(theme.space.lg)
        .surface(.e1, radius: theme.radius.md)
    }
}
```

Use `theme.motion.adapted(_:reduceMotion:)` around animated changes, and
`Hairline()` for dividers rather than system dividers.

The free SwiftPieces registry provides components, not the Pro
`design-system` item (`SPTheme` / `SPBrandTheme`). This folder supplies crate's
semantic token layer and style bridge for those free components; it can be
replaced by the Pro design system later if a SwiftPieces Pro key is added.
