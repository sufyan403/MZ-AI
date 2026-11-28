# Muse — MZ-AI-Workspace

A macOS SwiftUI app built from the **Muse — Home, Workspace & Notes** Claude Design
canvas: a chatbot, a collaborative board and a notes app that feed each other.

Open `MZ-AI-Workspace.xcodeproj` and run. The target uses Xcode's
file-system-synchronized group, so every file below is already in the build.

## Architecture — MVVM

```
MZ-AI-Workspace/
├── MuseApp.swift                  @main · scenes, window style, Settings
├── ContentView.swift              the window: rail/sidebar + screen + overlays
├── App/
│   └── MuseCommands.swift         menu bar + keyboard shortcuts
├── DesignSystem/                  tokens translated from the design
│   ├── Theme.swift                colours (light + dark), radii, motion, type
│   ├── Glass.swift                NSVisualEffectView bridge, card/popover/field
│   ├── Components.swift           buttons, chips, rows, search, avatars
│   └── Icons.swift                the design's icon set → SF Symbols
├── Models/                        plain Codable value types + the store
│   ├── Chat.swift  Note.swift  Board.swift  Project.swift  Collaborator.swift
│   └── WorkspaceStore.swift       one observable owner of all content
├── Services/
│   ├── AssistantService.swift     protocol + local streaming responder
│   ├── NetworkMonitor.swift       NWPathMonitor → online / low-data / offline
│   ├── PersistenceService.swift   atomic JSON in Application Support
│   ├── Pasteboard.swift
├── ViewModels/                    one per screen, all @MainActor @Observable
│   ├── AppModel.swift             composition root: services, routing, settings
│   └── Home / Chat / Notes / Board / Projects view models
└── Views/
    ├── Sidebar/   SidebarView (272) · IconRailView (76)
    ├── Home/      widget board: Workspace, Quick actions, Notes, Boards, What's new
    ├── Chat/      thread, tool strips, sources, reply actions, right rail
    ├── Notes/     list + editor, tasks, decision callout, Ask Muse
    ├── Workspace/ canvas, stickies, clusters, connectors, cursors, Muse panel
    ├── Projects/  grid, pinned card, project detail, New project dialog
    └── Shared/    composer, headers, connectivity, command palette, toasts
```

Views never touch a model directly: a view reads its view model, a view model
reads and mutates `WorkspaceStore`, and `AppModel` wires the three together and
owns navigation. Swapping `LocalAssistantService` for a real HTTP client is the
only change needed to talk to a live model.

## Design fidelity

| Design | In the app |
| --- | --- |
| Frosted glass over a tinted desktop | `NSVisualEffectView` (`.underWindowBackground`) + tint + corner glows |
| Radii 10 / 12 / 18 / 22, hairlines, inset highlight | `Metric` + `glassCard` / `glassPopover` / `glassField` |
| One blue accent `#6FA8FF`, violet for What's new | `MuseTheme.accent`, `MuseTheme.violet`; 4 accents in Settings |
| Light mode on inverted glass, accent `#2F6FE0` | `MuseTheme.light` |
| Inter + Space Grotesk | San Francisco; display face is SF Rounded (`Font.museDisplay`) |
| Custom traffic-light dots | the real window buttons (`.hiddenTitleBar`, sidebar top inset) |
| Hand-drawn 24px icons | SF Symbols, mapped in `Icons.swift` |

Hover and press states are on every control (`Motion.hover` / `Motion.press`),
selection animates with `Motion.select`, panels with `Motion.panel`.

## Mature-app behaviour

- **Connectivity** — `NWPathMonitor` drives a pill in every header. Offline, the
  composer says so, the message is queued, and it flushes on reconnect.
- **Persistence** — the whole workspace is written atomically to
  `~/Library/Application Support/MZ-AI-Workspace/workspace.json`, debounced ~0.9s
  after the last edit and on window close. Settings live in `UserDefaults`.
- **Keyboard** — ⌘N chat, ⇧⌘B board, ⇧⌘N note, ⇧⌘P project, ⌘K search,
  ⌘1–⌘4 screens, ⌘[ back, ⌃⌘S sidebar, ⌘S save, Return / ⇧Return in composers.
- **Streaming** — replies arrive token by token with a caret and a working Stop.
- Context menus, tooltips, accessibility labels, empty states, and a Settings
  sheet (⌘,) with appearance, accent, support links and Erase.
- **Sample workspace** — first run opens on the design's content (Billing
  rewrite, the Q4 planning board, its notes and chats; `SampleData.swift`).
  Boards, Notes, Projects and new chats show an illustrated empty state
  (`EmptyIllustration.swift`) when they have nothing to list.

## What's wired up

Everything in the design works locally; only the network is left for the API.

- **Composer** — attach files (📎, drag-and-drop), add images, system dictation;
  text and PDF attachments are read and sent with the request.
- **Model picker** — saved, and passed in every `AssistantRequest`.
- **Chat** — Share menu (copy / export Markdown / share sheet), 👍 / 👎 saved per
  reply, Jump to, rename, pin, move to project, delete.
- **Notes** — a rich editor like Apple Notes (`NSTextView`): the first line is
  the title; Title / Heading / Subheading / Body / Monospaced / Block Quote;
  bold, italic, underline, strikethrough; bulleted, dashed, numbered lists and
  clickable checklists (Return continues, empty item ends, Tab / ⇧Tab indent);
  text colour and highlight; links (⌘K); inline images and files (drag, paste
  or 📎); find (⌘F), spelling, undo; Notes' shortcuts (⇧⌘T/H/J/B/M, ⇧⌘L,
  ⇧⌘U, ⇧⌘7/8/9, ⌘[ ⌘]). Stored as an archived attributed string, with
  Markdown kept alongside for search, export and Muse. Tags, duplicate, move,
  export, delete.
- **Board** — a real `NSScrollView` canvas: pinch to zoom around your fingers,
  ⌘-scroll to zoom at the pointer, two-finger scroll with momentum, double-tap
  smart zoom, animated −/+/Fit, click the % for 100%. Tools: sticky, text,
  decision shape, pen, **arrow** (drag; snaps to items, heads: none / end /
  both), connector, frame, comment. Delete, Esc, tool letters, = − 0 1.
  **Clear board** (with confirm), and an **all-boards panel** on the right
  with search and New board. Ask Muse reads the board locally.
- **Projects** — settings dialog (edit, archive, delete), knowledge files copied into the container (open / reveal / remove).
- **Home** — activity bell, widget editing (hide / restore, saved), Summarise a
  document. **Sidebar** — Plans sheet, rename workspace, chat context menus.

Muse is single-person: no collaborators, live cursors, invites or sharing.

## Muse Pro (StoreKit 2)

- `PurchaseManager.swift` loads the plans at launch, buys, verifies every
  transaction, follows renewals / refunds (`Transaction.updates`) and restores.
  `app.isPro` is the only check the app makes.
- Product ids (`ProductID`): `muse.pro.weekly`, `muse.pro.monthly`
  (3-day free trial), `muse.pro.yearly` — create the same in App Store Connect.
- Testing: the shared `MZ-AI-Workspace` scheme runs with `Muse.storekit`.
  Debug › StoreKit › Manage Transactions to refund, expire or delete purchases.
- Free users: the premium screen at launch, **one** free chat question, and
  Save to note / Write it to a note / Chat → note / Share / Export / Copy as
  Markdown open the premium screen.

## Connecting the API

Implement `AssistantService` (`stream(_:)` and `envelope(for:)`) with an HTTP
client and set it in `AppModel`. `AssistantRequest` carries the prompt, history,
project instructions, chosen model and attachments. Also add
**Signing & Capabilities → App Sandbox → Outgoing Connections (Client)**.
Still waiting on a backend: real model replies and billing for Pro (each shows a clear message today).

## Project name

The first build failed with `error reading dependency file … unexpected
character in prerequisites`. That was the project *name*: the old path contained
a colon (`MZ AI: AI Workspace`), and Swift writes Makefile-style `.d` dependency
files in which a colon separates target from prerequisites — it escapes spaces
but not colons, so the build system cannot parse them. Hence this copy:
`MZ-AI-Workspace`, with no colon and no spaces anywhere in the path. The target
is `MZ-AI-Workspace`; the app shows in the Dock and menu bar as **MZ AI**
(`INFOPLIST_KEY_CFBundleDisplayName`).

The original folder is untouched and can be deleted once this one builds.
