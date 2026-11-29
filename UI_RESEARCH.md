# Framewise UI Research

**Research date:** 29 November 2026

**Purpose:** Evidence for the active native macOS interface rebuild. This research informs layout and interaction choices; it does not authorize copying product branding or artwork.

## Scope and version notes

I reviewed official product pages, user guides, release notes, and interface screenshots for Final Cut Pro, DaVinci Resolve, Premiere Pro, CapCut Desktop, InVideo Editor, and Apple Motion. The browser review included the official Final Cut Pro and Motion interface-guide screenshots, a CapCut desktop workflow screenshot, and official product/workspace pages. Blackmagic's 21.1 manual includes the Edit page, multitrack timeline, and Inspector screenshots; Adobe's help pages document saved layouts and panel navigation.

Version labels are not consistent across vendors' documentation. Apple's Final Cut Pro release notes list 12.4 while its guide version selector shows 13.0; Motion release notes list 6.4 while the guide selector shows 7.0. I use the release-notes label for release status and the guide screenshots for interface evidence. Resolve's official 21.1 reference manual and 21.1.2 release summary were current in the material reviewed. Adobe lists Premiere 27.0 in its November 2026 release notes. InVideo Editor's September 2026 announcement does not assign a desktop version. CapCut's official desktop pages do not expose a stable version number; its update instructions direct users to check Version in the app.

## Findings by product

### Final Cut Pro — primary reference

- The default editing window is organized around a media sidebar/browser, one large viewer, and a timeline along the bottom. The official interface guide labels the sidebar for libraries, the browser for selecting/skimming clips, the viewer for playback, and the timeline for editing.
- The timeline screenshot uses a compact time ruler, a left timeline index, thumbnail filmstrips on video clips, connected clips above the storyline, and visually distinct audio lanes with waveforms. This gives useful visual information without making the whole window a control panel.
- A second event viewer is available when needed; it is a deliberate optional comparison view, not a permanent second viewer. Workspace panes can be shown, hidden, resized, and saved as layouts.
- On-screen controls are placed over the picture for direct transform/effect work. This keeps routine adjustments close to the image while retaining the Inspector for parameter entry.
- The Magnetic Timeline is specific to Final Cut. Framewise must keep its conventional multitrack model and borrow the clarity of its clip presentation, compact controls, and panel hierarchy only.

### DaVinci Resolve — multitrack and Inspector reference

- The Edit workspace combines a media pool, viewer, right-side Inspector, and a dense multitrack timeline. Video clips use thumbnail imagery; audio lanes show waveforms and differentiated track colors.
- The Inspector groups settings by context (Video, Audio, Effects, Transition, Image, File), with collapsible parameter sections. Resolve supports giving more vertical room either to the Inspector or to the timeline.
- Track headers expose operational controls such as targeting, lock, sync, visibility, and mute. Controls should be compact, aligned, and only shown when Framewise implements their behavior.
- Resolve's Cut page uses a compact sequence overview above a detailed timeline. This is an optional future navigation aid; it should not displace the main editable timeline before Framewise has a clear need for it.

### Adobe Premiere Pro — editing interactions and media management

- Premiere treats layouts as named workspaces that users can arrange, save, switch, and reset. Panels resize to fit the window after rearrangement. The documented workspace list includes task-oriented layouts such as Assembly, Editing, Audio, Color, Captions and Graphics, and Review.
- Panel focus is explicit, panel navigation is keyboard-accessible, and shortcuts distinguish application-wide commands from panel-specific commands. This is a useful model for Framewise's keyboard layer and clear focus state.
- The media/project area, Source and Program monitors, Effects/Properties panels, and timeline can be reorganized rather than fixed in one layout. For Framewise, a few curated presets are more useful than a free-form docking system at this stage.
- Premiere 27.0 adds a project-aware AI Assistant panel; generated and manually edited material remains on the sequence. Its workflow supports the principle that an assistant proposes or performs ordinary reversible timeline operations.

### CapCut Desktop — accessible editing reference

- Official screenshots show a familiar arrangement: media and tools at the left, the preview in the center, contextual controls at the right, and a timeline along the bottom.
- The beginner route is legible: create a project, import or drag footage, edit on the timeline, then choose export settings. Top-level labels such as Video, Audio, Text, Transcript, Effects, Filters, and Transitions make capability discovery straightforward.
- Selection reveals a contextual edit toolbar and right-side properties. Transform, keyframe, speed, and colour controls are grouped in task language rather than requiring users to know effect-pipeline terminology.
- Borrow its clear entry points and guided empty states. Keep Framewise's deeper track, Inspector, and export behavior visible and native rather than turning the workspace into a social-template flow.

### InVideo Editor — natural-language AI workflow reference

- InVideo's 2026 Editor announcement describes an assistant editor beside a real multitrack timeline. The assistant can create a draft or perform a scoped task; the user can move, trim, undo, or remove each resulting clip.
- The product frames AI as work delegation: the human sets story intent; the assistant handles logging, candidate selection, silence/filler review, and first-pass assembly. This is the closest reference for Framewise's local creative assistant.
- The important interaction is reviewability: AI actions resolve to ordinary timeline objects and are inspectable before or after application. Framewise should preserve its stricter deterministic-plan validation and one-step undo even if its assistant uses a conversational prompt.
- The announcement also places task workspaces (Edit, Color, Audio) beside the assistant. Framewise can expose existing editing categories through contextual Inspector sections before introducing separate rooms.

### Apple Motion — native Inspector and parameter reference

- Motion's official guide shows an Inspector with context tabs for Properties, Behaviors, Filters, and Object. Sections expose controls appropriate to the selected item; a pin keeps an Inspector context stable across selection changes.
- Common actions have a compact HUD, while the full Inspector remains available for deeper controls. The Library and Inspector can move between left/right layouts; the timing pane has distinct timeline, audio timeline, and keyframe views.
- Toolbar controls can be shown with names or reduced to compact icons. This supports using labelled controls at onboarding density and compact controls in the professional workspace.
- Framewise should use native controls, explicit units, direct numeric editing, and reset affordances. A pinned Inspector and HUD are later enhancements, not requirements for the first layout milestone.

## Visual design decisions for Framewise

1. **Make the Program viewer the default focal area.** Keep a single primary viewer by default; offer Source and Compare through a compact segmented control. Compare remains useful for source review but should not permanently halve the Program image.
2. **Keep the conventional multitrack timeline.** Preserve independent video, title, caption, and audio lanes. Do not copy magnetic insert/delete behavior. Increase usable timeline height and keep its ruler, track identity, clip edges, waveforms, and playhead legible at practical zoom levels.
3. **Let the user reclaim space.** Browser and Inspector visibility, panel widths, viewer choice, timeline height, zoom, and snapping state should persist. Provide a native Workspace menu and simple, discoverable controls.
4. **Use compact, grouped controls.** Keep transport, edit, track, snap, and zoom controls in a short timeline toolbar. Use SF Symbols with tooltips and named menu items; avoid large card-like buttons and always-visible secondary tools.
5. **Make selected media the Inspector's organizing principle.** Keep Clip, Color, Audio, and Text controls contextual, with readable units and direct editing. Keep the conversational AI assistant in a separate collapsible pane. Only expose a control if it changes project state or is disabled with a clear reason.
6. **Use color as information.** Reserve a muted accent for selection, a distinct but restrained color for audio, captions, titles, and markers, and a high-contrast playhead. Keep selection outlines and trim targets visible against the dark canvas.
7. **Add visual footage cues.** Generate cached filmstrip thumbnails for visible video clips, retain waveform peak rendering for audio, and keep empty or missing-media states identifiable. Decode thumbnails off the main thread and bound cache memory for 16 GB machines.
8. **Keep AI adjacent and reversible.** Present a prompt and validated plan in a collapsible assistant surface. Show the concrete proposed edits, target clips, timing, and any unsupported request before Apply. Applying remains a deterministic, undoable timeline edit.
9. **Use macOS conventions.** Keep the native title bar, traffic lights, menu bar, standard file panels, keyboard focus, VoiceOver labels, and window restoration. Use subtle separators and system typography instead of custom window chrome.
10. **Treat export as a task.** Keep the current save/export path familiar, make codec and frame-size choices explicit, and show render progress and completion/errors in a compact task/status surface.

## Sources

| Product | Official source | Version/status used | Areas reviewed |
|---|---|---|---|
| Final Cut Pro | [Interface guide](https://support.apple.com/en-gb/guide/final-cut-pro/ver92bd100a/mac), [arrange the main window](https://support.apple.com/en-in/guide/final-cut-pro/ver2a27194eb/mac), [release notes](https://support.apple.com/en-us/102825), [product page](https://www.apple.com/final-cut-pro/) | Release notes list 12.4; guide selector showed 13.0 | Main interface, optional Event Viewer, timeline/index, resizing and show/hide, official screenshots |
| DaVinci Resolve | [Edit page](https://www.blackmagicdesign.com/products/davinciresolve/edit), [21.1 Reference Manual](https://documents.blackmagicdesign.com/UserManuals/DaVinci_Resolve_21.1_Reference_Manual.pdf), [21.1 announcement](https://www.blackmagicdesign.com/media/partial/release/20260908-03), [current release summary](https://www.blackmagicdesign.com/support/partial/llm-release-notes-summary) | Manual 21.1; support summary lists 21.1.2 | Edit workspace, Inspector, multitrack timeline, thumbnails, audio waveforms, trim and track-header controls |
| Premiere Pro | [Workspace overview](https://helpx.adobe.com/premiere/desktop/get-started/tour-the-workspace/what-are-workspaces.html), [save/reset workspaces](https://helpx.adobe.com/premiere/desktop/get-started/tour-the-workspace/change-create-reset-workspaces.html), [keyboard panel navigation](https://helpx.adobe.com/premiere/desktop/get-started/set-up-accessibility-features/navigate-premiere-using-the-keyboard.html), [release notes](https://helpx.adobe.com/premiere/desktop/whats-new/release-notes.html) | 27.0, November 2026 release notes | Workspace saving, panel resizing/focus/shortcuts, AI assistant and current interface workflows |
| CapCut Desktop | [Desktop editing guide](https://www.capcut.com/resource/capcut-for-laptop), [editing workflow](https://www.capcut.com/resource/how-to-use-capcut), [version update guide](https://www.capcut.com/help/update-capcut-pc-for-latest-version) | Desktop version is checked in-app; article dated September 2026 | Import, timeline, contextual editing, basic adjustments and export screenshots |
| InVideo Editor | [Editor announcement](https://invideo.io/news/introducing-invideo-editor/), [agentic editing FAQ](https://invideo.io/faq/agentic-video-editing/) | Announced September 1, 2026 | Assistant editor, editable first draft, multitrack operations, reviewability and undo |
| Apple Motion | [Motion interface guide](https://support.apple.com/en-by/guide/motion/motna544e594/mac), [Window menu](https://support.apple.com/en-ae/guide/motion/motn11e73786/mac), [release notes](https://support.apple.com/en-ae/102746), [guide PDF](https://help.apple.com/pdf/motion/en_US/motion-user-guide.pdf) | Release notes list 6.4; guide selector showed 7.0 | Inspector categories, pinning, HUD, workspaces, timing pane, toolbar and parameter controls |

## Direct screenshot comparison and implementation review

On 29 November 2026, I viewed Apple's actual [Final Cut Pro workspace screenshot](https://help.apple.com/assets/6679A72E92E641B6D907CD0C/6679A72FE32D2BB3610F762B/en_US/124d63ffb0c5d1bac2a7d1305789647c.png) from the [official interface guide](https://support.apple.com/en-gb/guide/final-cut-pro/ver2a27194eb/mac). The earlier captures `build/FramewiseWorkrooWorkspaceReviewCurrent.png` and `build/FramewiseWorkrooWorkspaceFinal.png` are pre-redesign references. The composition review uses the later [Inspector layout](build/FramewiseWorkrooWorkspaceRedesignInspector.png) and [AI layout](build/FramewiseWorkrooWorkspaceRedesignAssistant.png), captured from a populated isolated Workroo project with actual C0046.MP4 footage and B-roll. These show 9 source items and 18 timeline clip instances, V2 B-roll over V1 interview, an editable title, continuous interview audio on A1, muted B-roll audio with waveform on A2, and the supplied captions. The review project is disposable and does not replace or save over the user's edit.

The primary structural difference in the preceding Framewise UI was that the timeline sat under the viewer column, so it did not read as a complete editing workspace. The rebuild gives the timeline the full bottom edge and moves Media, the central monitor, Inspector, and an optional AI pane into a resizable upper workspace. Compared with Final Cut, Framewise has a taller timeline because its conventional track model exposes six visible lanes at once; reducing it to the reference screenshot's roughly 30% height would clip useful caption, video, and audio context at this window size. The default viewer stays a single large Program monitor, with Source and Compare available as choices. The AI pane is genuinely separate and can be opened while the Program monitor remains the main picture area.

The first capture exposed a second “Program / Ready” strip and repeated project metadata; both were removed. The redesign screenshots show one compact viewer status row, the correct Workroo picture with Program `Ready`, and one project identity in the native toolbar. A review copy once showed an unavailable player message, but it did not reproduce in the populated redesign captures or the independent composition probe. The populated app's accessibility tree exceeded the computer-use capture timeout, so those actual-window screenshots were captured from the isolated review process. They confirm picture, filmstrips, waveforms, all six track rows, and the optional conversational assistant. The latest status-footer cleanup is source/build verified; the older PNGs still show their capture-time “Opened…” footer and should be refreshed at the next successful populated-window capture.

| Area | Final Cut Pro reference | Framewise populated review | Design decision / remaining check |
|---|---|---|---|
| Workspace structure | Browser at left, one viewer, Inspector at right, timeline along the full bottom | The rebuilt Framewise screenshot uses the same hierarchy; the assistant occupies the same right-side dock only when selected | Composition follows the reference family, keeps the viewer dominant, and preserves a conventional multitrack timeline. The dock can switch or collapse; narrow-width resizing remains open. |
| Timeline | Full width with compact ruler, filmstrips, and audio waveforms | Full-width V2/V1/T1/A1/A2/CC rows with thumbnail clips, caption blocks, continuous interview waveform, and B-roll waveforms | Six operational rows justify a taller timeline than the Apple reference. Keep the readable 46-point rows and adaptive ruler; fit the sequence horizontally instead of hiding tracks. |
| Media browser | Sidebar plus browser with skimming and browser controls | Searchable two-column thumbnail browser with duration and source dimensions; Workroo thumbnails are real interview/B-roll frames | Preserve the scan-first thumbnail grid. Increase secondary metadata contrast only if it remains legible beside selected states and does not compete with thumbnails. |
| Viewer | Large primary image with dedicated playback controls | Large Program monitor with Source/Program/Compare modes, centered transport, timecode, scrubber, meter, and Ready status | Keep Program as the default and keep transport directly attached to the picture. Compare rendering and narrow-window sizing remain open checks. |
| Inspector / assistant | Contextual Inspector without an AI conversation column | Clip/Color/Audio/Text Inspector or a distinct conversational panel with model, transcript, composer, plan review, and close control | Keep AI out of Inspector sections while sharing the same resizable dock to protect viewer width. The chat history and plan review remain conversational when a model and selected clip are available. |
| Toolbar / status | Compact native toolbar and clear panel boundaries | Native macOS toolbar, SF Symbols, Workspace menu shortcuts, panel resize handles, and a minimal footer | Keep panel toggles and file actions in the system toolbar. Keep audio meters beside transport and the footer focused on current status. |

The selected-clip visual pass confirmed that the Inspector updates to the chosen Workroo B-roll item (track, timing, source in-point, and linked audio), while the separate assistant identifies that same clip as its target. The timeline Fit command returns the horizontal viewport to frame zero after changing scale and uses Shift–Z. It builds and the scale tests pass; a fresh pointer-level verification of that scroll reset remains open. `.frameproj` is declared as a JSON-based document type. In the latest isolated visual attempt, the native picker recognized `FramewiseWorkrooVisualReview.frameproj` as a Framewise Project but kept Open disabled and then stopped responding. A temporary experiment adding JSON as a second Open type did not change the picker, so that broader allowance was removed; do not treat this attempt as proof the latest clone can reopen the project. Existing project repository tests and earlier hands-on recovery/relink/save checks remain intact; repeat the native open flow in a clean review clone before closing the compatibility check.

## Implementation recommendations and status

### Completed composition work

- [x] Give the multitrack timeline the full application width and keep its track headers visually aligned with horizontally scrolling lanes.
- [x] Use real footage thumbnails in a searchable media browser; keep the selected media and duration obvious.
- [x] Keep Program as the default central viewer, add dedicated transport, and offer Source/Compare modes.
- [x] Separate the reviewable local AI conversation from the Inspector; persist pane visibility and widths.
- [x] Preserve the project-backed clip, audio, caption, title, marker, track, and export actions while replacing the workspace view hierarchy.
- [x] Compare the populated Framewise workspace against the actual official Final Cut screenshot and record the resulting visual changes here.
- [x] Run the full arm64 test bundle after the composition rebuild: the direct runner passed 65 tests in 4 suites. The `xcodebuild test` launcher still stalls before loading its test bundle on this Mac.
- [x] Add a sequence-fit command and adaptive major/minor ruler ticks; keep long-sequence label creation bounded.
- [x] Re-capture actual Workroo footage in the rebuilt workspace after the header/status cleanup, including a second capture with the AI conversation pane open.

### Still open

- Inspect selected video/audio/title/caption states in the compact Inspector, then verify pane resizing and keyboard focus at standard and narrow window widths.
- Review adaptive filmstrip sampling, timeline overview/navigation, and editable controls only where the source model and actions are complete.
- Continue the separate Workroo editorial benchmark and local-Ollama plan checks; this UI pass does not establish documentary quality, full-length multitrack performance, or AI edit quality.

## 30 November: direct workspace comparison and composition revision

I opened Apple's actual labeled Final Cut Pro workspace image in the browser and compared it beside the saved populated Framewise capture `build/FramewiseWorkrooWorkspaceFinal.png`. The Apple image identifies the Sidebar, Browser, Viewer, Inspector, and Timeline in one window: [Apple's main-window layout guide](https://support.apple.com/en-in/guide/final-cut-pro/ver2a27194eb/mac) and [the inspected official workspace image](https://help.apple.com/assets/6679A72E92E641B6D907CD0C/6679A72FE32D2BB3610F762B/ja_JP/124d63ffb0c5d1bac2a7d1305789647c.png).

| Visual comparison | Framewise before this pass | Final Cut Pro reference | Change made |
|---|---|---|---|
| Viewer width | The media browser, viewer, Inspector, and AI conversation each occupied a separate column. With both right-side panes open, the central viewer was reduced to roughly two-fifths of the window. | One viewer sits between the media browser and a single contextual Inspector. The AI assistant is not part of that permanent five-column composition. | Inspector and AI now share one resizable right dock. Choosing AI replaces the Inspector in that dock instead of adding another column, keeping the viewer wide in either mode. |
| Workspace hierarchy | Five simultaneous top regions competed with the timeline for attention. | Four clear work zones: media, viewer, Inspector, and the full-width timeline. | Keep the browser, dominant viewer, and full-width multitrack timeline as the stable editing composition; expose AI as an alternate right-side task pane. |
| Footer | The bottom strip repeated frame rate, media count, clip count, and audio meters as always-visible technical readouts. | The reference keeps controls attached to the area they serve and avoids a developer-style dashboard footer. | Move live audio meters beside viewer transport and leave the footer for the current compact status message. |
| Editing compatibility | Framewise already showed actual C0046.MP4 and B-roll thumbnails, six track types, continuous interview audio, title/caption lanes, and waveforms. | Final Cut's filmstrips and audio lanes use small, persistent visual cues within a dense timeline. | Preserve Framewise's conventional tracks, thumbnails, and waveforms; do not adopt magnetic-track behavior or replace the existing editing engine. |

The redesign uses native toolbar toggles and the Workspace menu to switch between Inspector and AI; each toggled panel can also be hidden. The chosen panel and each panel's width remain persisted. The populated screenshots show both modes. The latest saved PNGs predate a small footer cleanup, and a fresh native Open attempt in a new clone failed at the picker, so refresh screenshots and repeat the project-open interaction in the next visual verification pass.

## 30 November: renewed professional-editor comparison

The current source comparison keeps Apple's workspace guide as the primary authority: the Browser, Viewer, Inspector, and Timeline can be shown, hidden, and resized within one window. I rechecked this against Apple's actual labelled [Final Cut Pro screenshot](https://help.apple.com/assets/6679A72E92E641B6D907CD0C/6679A72FE32D2BB3610F762B/ja_JP/124d63ffb0c5d1bac2a7d1305789647c.png) and [workspace guidance](https://support.apple.com/en-in/guide/final-cut-pro/ver2a27194eb/mac). DaVinci Resolve's [21.1 reference manual](https://documents.blackmagicdesign.com/UserManuals/DaVinci_Resolve_21.1_Reference_Manual.pdf) reinforces a thumbnail Media Pool, single viewer option, right-side Inspector, and multitrack timeline; Adobe's [current Program Monitor overview](https://helpx.adobe.com/premiere/desktop/get-started/source-and-program-monitor-adjustments/about-source-monitor-and-program-monitor.html) supports timecode, cueing, and playback controls attached to the viewer.

The direct screenshot comparison shows the new Framewise composition has a clear reading order: browser on the left, one large Program image in the center, one contextual right dock, then a full-width timeline below. The new dock removes a permanent fifth upper column and preserves viewer width while keeping the AI assistant separate from Inspector controls. The 6-track Workroo layout needs more vertical timeline space than Final Cut's sample because captions, titles, two picture lanes, and two audio lanes are visible together. Current colored track accents remain restrained to the lane edge and clip tint, while filmstrips and waveforms carry the useful content. Avoid adding dashboard-style technical summaries or another permanent upper pane.

### Final refinement and freeze gate

The populated Workroo screen in `build/FramewiseWorkrooWorkspaceWithAIReview.png` was inspected against the official Final Cut image above. It uses a filmstrip media browser, a large Source/Program viewer, transport attached below the picture, contextual Inspector/AI surfaces, and a full-width six-lane timeline with interview picture, B-roll, linked sound, title, captions, filmstrips, and waveforms. The remaining imbalance was horizontal: the right-side utility panes and media browser narrowed the viewer. The final refinement widens their saved defaults slightly for legibility while reducing repeated Inspector spacing and collapsing the less-frequent quiet-pause review section.

The native project picker is correctly registered as “Framewise Project” and visibly enables Open after a `.frameproj` row is selected. An isolated native Open action completed and produced a recovery file identical to the selected Workroo project. A native import action on the 7.92 GB interview also completed and persisted the expected media metadata. The accessibility bridge timed out after the native panel closed; shell evidence showed the app's main thread idle and both operations' recovery data intact. No new major layout cycle is warranted. Keep the established composition frozen and spend upcoming implementation time on project-wide local creative editing.

Acceptance focus for the next phase: assistant context must cover all imported assets, transcript evidence, existing timeline structure, and the user's full brief; plans must become ordinary validated timeline edits; Workroo review must judge narrative, pace, B-roll relevance, sound, captions, and export quality.
