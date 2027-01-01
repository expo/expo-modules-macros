# LLP 0007: Names that React Native uses

**Type:** Decision
**Status:** Draft
**Systems:** Macros
**Author:** Tomasz Sapeta
**Date:** 2027-01-01
**Related:** LLP 0000, LLP 0002

React Native gives some names a meaning on every native view. A view that uses one of them for its own event fails only at run time, and the error doesn't show the Swift declaration. So the macros hold lists of these names and report a use at compile time.

## Event names

React Native gives every native view a set of base events, and each one is either bubbling or direct. Core registers each event of a view as a direct event.

`@ViewProps` reports an event that has the type of a bubbling base event (`bubblingEventNameDiagnostic` in `Macros/ViewPropsMacro.swift`). In a development build, React Native throws "Event cannot be both direct and bubbling" for such a view, and the view doesn't render (`processEventTypes` in `Libraries/Renderer/shims/ReactNativeViewConfigRegistry.js`) `[observed]`.

The check compares event types, not prop names, because React Native does. `onPress` and `press` both have the type `topPress`.

The check leaves out two groups of names:

- **Direct base events**, such as `onLayout`. The view renders, and the base event and the event of the view go to the same handler. A prop with the same type and another name, such as `layout`, can get no event: React Native keeps the prop name that was registered first for a type `[observed]`.
- **Names that are bubbling only on Android**, such as `onSelect`. The macros don't build the Android view.

## macOS names on every platform

React Native for macOS has three more bubbling base events: `onAuxClick`, `onKeyDown` and `onKeyUp`. `@ViewProps` reports them in every build, also in a build for iOS, where React Native doesn't have them. The message names macOS.

- The same props struct can build for iOS and macOS. An error only in the macOS build would come after the view and its JavaScript already use the name.
- `onKeyDown` and `onKeyUp` are bubbling on Android too (`BaseViewConfig.android.js`) `[observed]`. A component with the same props on both platforms can't use them there either.
- `expand` has no build configuration ([LLP 0002](./0002-macro-and-scanner-parity.spec.md#the-macros)), so it couldn't report the same errors as the compiler.

The cost is that a view that never builds for macOS can't use the three names.

## Updates of the lists

The lists are copies. Nothing compares them with React Native, so compare them when `expo/expo` moves to another version of React Native.

| List | Source |
| --- | --- |
| `bubblingEventTypes` in `Macros/ViewPropsMacro.swift` | `bubblingEventTypes` in `Libraries/NativeComponent/BaseViewConfig.ios.js` of `react-native` |
| `macOSBubblingEventTypes` in `Macros/ViewPropsMacro.swift` | `bubblingEventTypes` in `BaseViewConfig.macos.js` and `BaseViewConfig.ios.js` of `react-native-macos`, without the types of the first list |

## Open questions

1. **Direct base events.** Nobody has decided whether `@ViewProps` must report them as an error, as a warning, or not at all. The answer can differ for the exact name (`onLayout`) and for another name with the same type (`layout`).
