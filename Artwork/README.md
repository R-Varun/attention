# Attention artwork

The folded corner and single-storey “a” tie the app icon to the wordmark and menu bar icon. The wordmark uses original vector paths in [light](Logo.svg) and [dark](Logo-dark.svg) variants. The [app icon](Attention.icon/Assets/Attention.png) was created with OpenAI image generation without a third-party reference image.

Xcode compiles the [Icon Composer project](Attention.icon/icon.json) as part of the [app build](../scripts/build-app.sh). The [icon script](../scripts/icon.swift) also generates ten fallback sizes for macOS.

The README shows the app’s SwiftUI views with sample data on an illustrated desktop. The browser example uses a mock page. All examples use fictional notes.
