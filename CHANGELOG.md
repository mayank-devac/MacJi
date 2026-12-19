# Changelog

All notable changes to MacJi. Versions follow [Semantic Versioning](https://semver.org).
Write notes under **Unreleased**; `scripts/bump-version.sh` moves them under a dated heading and
`scripts/release.py` publishes that section as the update's release notes.

## [Unreleased]

## [0.5.0] - 2026-12-19

### Added
- ⏸️ Pause MacJi in the menu-bar menu: the inline panels, autocomplete and aliases stop until you
  choose Resume MacJi or relaunch. The picker keeps working, and the rocket becomes a yellow
  pause sign.

### Changed
- 🚀 New app icon: a rocket on a blue tile. The menu-bar icon is a rocket too.
- 🔁 One mode button left of the picker's search field replaces the Emoji / Symbols / Emoticons
  tab bar, so the picker is shorter. Click for the next mode, Shift-click for the previous one,
  hold or right-click to pick from all. ⌘1–⌘3 still work.
- 🔎 The picker's search covers Emoji, Symbols and Emoticons at once. The current mode's matches
  come first, then each other mode's under its own heading. Pick a category to search just the
  current mode.

### Fixed
- 🔔 Updates found by the automatic check are no longer hidden. MacJi has no Dock icon, so the
  update window opened behind the app you were using. Now a dot on the menu-bar rocket and an
  "Update to MacJi …" row in its menu show the update and bring the window to the front.
- 🔕 No more "MacJi is paused" notifications after you leave Terminal. MacJi now checks again a
  second after an app switch, and only an app in the background that still holds Secure Input
  counts. When one does, the menu-bar rocket turns into a red pause sign, and the menu and
  Settings show "Paused by …" with a How to fix… button.

## [0.4.3] - 2026-12-07

### Fixed
- ⌨️ The ✕ in Settings › Emoji Picker › Open picker now clears the shortcut, so you can record
  a new one. Before, clicking it only selected the old shortcut (KeyboardShortcuts 3.1.0).
- ⌨️ Recording a shortcut that another app already uses no longer triggers that app. MacJi
  saves it and warns that the other app (or macOS) uses it too.
- 🔤 The picker shortcut field is wide enough to show "⌃⌥⌘Space" in full.
- 🪟 The Settings window keeps one size; you can still move it.

## [0.4.2] - 2026-11-29

### Added
- ⌫ Delete right after a text alias converts puts back what you typed: → becomes `->` again,
  ↔ becomes `<->`. It works once; a second Delete, or any other key, click or app switch in
  between, behaves as usual.

## [0.4.1] - 2026-11-28

### Fixed
- ⌨️ A key typed straight after a text alias, or after Return in the panel, no longer gets in
  front of the replacement. Return can still be overtaken if the panel hasn't caught up with your
  typing.

## [0.4.0] - 2026-11-27

Feedback from inside the app 💬

### Added
- 💬 Send Feedback: Settings › About › Send Feedback… sends a bug, a feature idea or anything else
  by email (no account needed) or as a filled-in GitHub issue. Tick **Include technical details**
  to add only the MacJi and macOS versions and the Accessibility and Secure Input state; the form
  shows exactly what will be sent.
- 📮 If your default email reader is a browser, or you have none, Send Email opens Gmail's compose
  page with the draft filled in.
- 🌐 A feedback page on the website does the same without the app, with its own **Compose in Gmail**
  button, and replaces the website's "Report an issue" link.
- 🙂 On that page a face made of dots wears the mood you pick, watches you type and winks when your
  draft opens.
- 🌠 Type `::` or `##` anywhere on the website's home page to open the panel and stick your pick
  on the page.

### Changed
- 👋 Quit MacJi in Settings is now a power icon in the About section.
- 📝 Bug reports and feature requests on GitHub are now short forms that ask for what's needed.
- 🔒 Security problems can also be reported privately by email, without a GitHub account.

## [0.3.0] - 2026-11-27

Symbols, emoticons and your own aliases 🔣

### Added
- 🔣 Symbol panel: type `##` and a word (`##arrow`, `##euro`, `##cmd`) for more than 2,000
  Unicode symbols. Tab and Shift-Tab switch between categories.
- 😄 Emoticons: start typing one (`^_`, `o_`) and MacJi suggests the rest, from more than 450
  ASCII emoticons and kaomoji. Settings sets how many characters it waits for, or turns it off,
  and you can add a trigger to search emoticons by name.
- ✍️ Aliases: `->` becomes →, `!=` ≠, `(c)` © as you type, in any app. Turn single aliases off,
  hide the ones you never want to see, and add your own with several spellings and outputs.
  Emoticon aliases such as `:)` → 🙂 start off; turn on the ones you want.
- 🔎 Your aliases show first when you search any panel or the picker, by name.
- 🧭 Emoji, Symbols and Emoticonss in the picker (⌘1–⌘3), each with its own recents.
- 🌠 The panels list the glyphs you use most first.

### Changed
- ⚙️ Open at login sits right under Accessibility in Settings; the rest of General is now Updates.
- 🧹 With every typing feature off, MacJi stops watching the keyboard entirely.

## [0.2.0] - 2026-11-26

### Added
- ⚙️ Settings button in the emoji picker, beside the search field.
- 👋 Quit MacJi button at the bottom of Settings.

## [0.1.1] - 2026-11-26

The first release of MacJi 🎉 Emoji anywhere on your Mac, straight from the keyboard.

### Added
- ⌨️ Inline panel: type `::` and a term in any app (`::rocket`) and pick an emoji under the caret.
  Return inserts it 🚀, Shift-Return copies it, Esc closes the panel.
- 😀 Emoji picker in the menu bar with search, categories, recents and keyboard navigation.
  Return copies, Option-Return copies and keeps the picker open.
- ⚡️ Global shortcut for the picker (default ⌃⌥⌘Space); it opens at the caret when the icon is hidden.
- ⚙️ Settings: Accessibility status, shortcut, trigger, menu-bar icon, open at login, automatic updates.
- 🔄 Automatic updates, signed with EdDSA so only genuine MacJi updates install.

### First launch
- 🔐 MacJi isn't notarized: open it once from System Settings → Privacy & Security → Open Anyway,
  then turn on Accessibility for MacJi when it asks.
- 💻 Needs macOS 14.6 or later.
