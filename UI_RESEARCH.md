# Framewise UI Research

**Research date:** 29 November 2026

**Purpose:** Evidence for the active native macOS interface rebuild. This research informs layout and interaction choices; it does not authorize copying product branding or artwork.

## Scope and version notes

I reviewed official product pages, user guides, release notes, and interface screenshots for Final Cut Pro, DaVinci Resolve, Premiere Pro, CapCut Desktop, InVideo Editor, and Apple Motion. The browser review included the official Final Cut Pro and Motion interface-guide screenshots, a CapCut desktop workflow screenshot, and official product/workspace pages. Blackmagic's 21.1 manual includes the Edit page, multitrack timeline, and Inspector screenshots; Adobe's help pages document saved layouts and panel navigation.

Version labels are not consistent across vendors' documentation. Apple's Final Cut Pro release notes list 12.4 while its guide version selector shows 13.0; Motion release notes list 6.4 while the guide selector shows 7.0. I use the release-notes label for release status and the guide screenshots for interface evidence. Resolve's official 21.1 reference manual and 21.1.2 release summary were current in the material reviewed. Adobe lists Premiere 27.0 in its November 2026 release notes. InVideo Editor's September 2026 announcement does not assign a desktop version. CapCut's official desktop pages do not expose a stable version number; its update instructions direct users to check Version in the app.

## Resolve timeline and workspace comparison — 2 December 2026

The user's supplied timeline image is Framewise's target screenshot, not a Resolve screenshot. It is now used as the concrete design target for the timeline. Resolve was separately studied live through Computer Use. The installed version is 21.2.0.6; the Workroo project and its `Timeline 1` were inspected read-only. Resolve's Edit page uses a media browser at left, viewer above, contextual Inspector at right, and a dense full-width multitrack timeline below. The observed timeline contains linked V1/A1 interview media at 25 fps. No Resolve project, media, preference or timeline was changed.

Framewise's current Edit timeline is structurally close to the supplied target: its track rail is about 10% of window width, standard lanes are 42 points high, ruler labels use `MM:SS.mmm` at 50-second intervals, and V2/V1/T1/A1/A2/CC lanes use blue video, purple title, green audio and orange caption identity. It has video filmstrips, continuous audio waveform, a playhead, selected blue tool, red edit commands and a compact status strip. Compared with the supplied image, its remaining visible differences are the exact icon silhouettes/spacing and some clip/track styling. Compared with Resolve's complete Edit page, Framewise also retains its own native title bar and persistent six-workspace dock. This is a close timeline-structure match, not a claim of pixel identity.

On 2 December, I captured the running arm64 Framewise build in all six workspaces using the populated disposable `build/FramewiseWorkrooLayoutReview.frameproj`: Media, Cut, Edit, Color, Audio and Deliver. Each page changes the actual panel composition rather than only changing the selected tab. The workspace descriptions and behavior are in the handoff above. The review changed only workspace selection and panel selection; no project edits, save, render, or media operations occurred.

The six Framewise destinations correspond to implemented capabilities only. It omits Resolve's Fusion page, uses Audio for the supported Fairlight-style work, and does not pretend to provide unsupported scopes, nodes, render queues or audio processors. Preserve Framewise's own identity and keep the timeline/editor engine unchanged while making future visual refinements.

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

## 2 December: recoverable media states in the populated editor

The running arm64 build was checked against the populated, disposable Workroo layout-review project. The interview source had a usable thumbnail, while B-roll media could not be read on this Mac. Framewise now distinguishes that failure in the Media Pool with a “No Preview” tile, retains a visible source-replacement action beside Insert, and offers per-item replace/relink, retry-thumbnail, and insert actions from the context menu. The Program viewer names the unreadable clip and points to the Media Pool for recovery. This follows Resolve's principle of keeping asset management close to the timeline while giving a failed item an actionable recovery path.

The native relink panel opened from the new footer action and was cancelled. No media was replaced; the review project was returned to the library without saving or exporting. The readable interview filmstrip and audio waveform remained visible, but the original B-roll still needs a healthy source before Program playback can succeed. The arm64 Debug build succeeded; the regression suite was not run for this focused UI change. The renderer continues to reject unreadable media instead of omitting it from the composition.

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
| Viewer width | The media browser, viewer, Inspector, and AI conversation each occupied a separate column. With both right-side panes open, the central viewer was reduced to roughly two-fifths of the window. | One viewer sits between the media browser and a single contextual Inspector. The AI assistant is not part of that permanent five-column composition. | Inspector and AI now occupy independent, resizable adjacent columns. Each can be hidden separately, so users can keep the contextual Inspector open while using the Mentor. The viewer retains a defined minimum width as the side panes adapt. |
| Workspace hierarchy | The original upper layout let the Inspector and AI compete for one mutually exclusive slot. | Four clear work zones: media, viewer, Inspector, and the full-width timeline. | Keep media and the dominant viewer central, with compact independent Inspector and Mentor panes at right and the full-width multitrack timeline below. The additional pane is a deliberate Framewise-specific workspace need. |
| Footer | The bottom strip repeated frame rate, media count, clip count, and audio meters as always-visible technical readouts. | The reference keeps controls attached to the area they serve and avoids a developer-style dashboard footer. | Move live audio meters beside viewer transport and leave the footer for the current compact status message. |
| Editing compatibility | Framewise already showed actual C0046.MP4 and B-roll thumbnails, six track types, continuous interview audio, title/caption lanes, and waveforms. | Final Cut's filmstrips and audio lanes use small, persistent visual cues within a dense timeline. | Preserve Framewise's conventional tracks, thumbnails, and waveforms; do not adopt magnetic-track behavior or replace the existing editing engine. |

The redesign uses independent native toolbar toggles and Workspace menu items for Inspector and AI Mentor. Both may remain visible together, each can be hidden separately, and their widths remain persisted independently. The populated screenshot review confirmed the two-pane arrangement and full-width timeline. The latest saved PNGs predate this composition change, so refresh visual artifacts in a later screenshot pass.

## 30 November: renewed professional-editor comparison

The current source comparison keeps Apple's workspace guide as the primary authority: the Browser, Viewer, Inspector, and Timeline can be shown, hidden, and resized within one window. I rechecked this against Apple's actual labelled [Final Cut Pro screenshot](https://help.apple.com/assets/6679A72E92E641B6D907CD0C/6679A72FE32D2BB3610F762B/ja_JP/124d63ffb0c5d1bac2a7d1305789647c.png) and [workspace guidance](https://support.apple.com/en-in/guide/final-cut-pro/ver2a27194eb/mac). DaVinci Resolve's [21.1 reference manual](https://documents.blackmagicdesign.com/UserManuals/DaVinci_Resolve_21.1_Reference_Manual.pdf) reinforces a thumbnail Media Pool, single viewer option, right-side Inspector, and multitrack timeline; Adobe's [current Program Monitor overview](https://helpx.adobe.com/premiere/desktop/get-started/source-and-program-monitor-adjustments/about-source-monitor-and-program-monitor.html) supports timecode, cueing, and playback controls attached to the viewer.

The direct screenshot comparison shows Framewise's current composition has a clear reading order: browser on the left, Program viewer in the center, independently resizable Inspector and AI Mentor at right, then a full-width timeline below. Unlike Final Cut's simpler four-zone reference, Framewise keeps the Mentor available beside the contextual Inspector; the side panes adapt while preserving a minimum useful viewer width. The 6-track Workroo layout needs more vertical timeline space than Final Cut's sample because captions, titles, two picture lanes, and two audio lanes are visible together. Current colored track accents remain restrained to the lane edge and clip tint, while filmstrips and waveforms carry the useful content. Avoid dashboard-style technical summaries.

### Final refinement and freeze gate

The populated Workroo screen in `build/FramewiseWorkrooWorkspaceWithAIReview.png` was inspected against the official Final Cut image above. It uses a filmstrip media browser, a large Source/Program viewer, transport attached below the picture, contextual Inspector/AI surfaces, and a full-width six-lane timeline with interview picture, B-roll, linked sound, title, captions, filmstrips, and waveforms. The remaining imbalance was horizontal: the right-side utility panes and media browser narrowed the viewer. The final refinement widens their saved defaults slightly for legibility while reducing repeated Inspector spacing and collapsing the less-frequent quiet-pause review section.

The native project picker is correctly registered as “Framewise Project” and visibly enables Open after a `.frameproj` row is selected. An isolated native Open action completed and produced a recovery file identical to the selected Workroo project. A native import action on the 7.92 GB interview also completed and persisted the expected media metadata. The accessibility bridge timed out after the native panel closed; shell evidence showed the app's main thread idle and both operations' recovery data intact. No new major layout cycle is warranted. Keep the established composition frozen and spend upcoming implementation time on project-wide local creative editing.

Acceptance focus for the next phase: assistant context must cover all imported assets, transcript evidence, existing timeline structure, and the user's full brief; plans must become ordinary validated timeline edits; Workroo review must judge narrative, pace, B-roll relevance, sound, captions, and export quality.
## 1 December 2026 — DaVinci Resolve hands-on tour and Framewise overhaul

DaVinci Resolve 21, installed on this Mac, was the primary hands-on reference. The Workroo project was opened for inspection only; its timeline, media, and project settings were not changed or saved. Final Cut Pro and Premiere Pro were not installed, so their references remain official documentation and product demonstrations.

### What the live Resolve interface showed

- **Project Manager:** Local/Network/Cloud collection tabs; thumbnail and list modes; New Project tile; searchable project grid; sort, zoom, details, and import/export actions. Existing-project Open and New Project are anchored in the bottom action bar.
- **Media:** storage/bin navigation at left, source viewer and transport in the upper area, and a dense thumbnail/list Media Pool beneath. Search, bin selection, relink and clip metadata are adjacent to the media they affect.
- **Edit:** one large viewer in the center, Media Pool/bin navigation at left, contextual Inspector at right, and a multitrack timeline spanning the lower workspace. The timeline keeps track headers, ruler, clips, playhead, and editing tools together. Selection, Trim and Blade are distinct modes; snapping and linked-selection controls are visible in the same row.
- **Inspector:** compact contextual tabs and expandable parameter groups. Video controls include Transform, Crop, Composite/Opacity, speed and scaling. Audio, Effects, Transitions, Image and File details stay scoped to the current selection.
- **Cut:** source/program viewing and compact insert/append/overwrite actions support fast assembly, with timeline views directly below.
- **Fusion, Color and Fairlight:** these are task-specific professional workspaces rather than decorative controls. Fusion uses a node graph; Color combines viewer, nodes, grading tools and scopes; Fairlight gives the multitrack mixer and loudness/meters clear space.
- **Deliver:** export settings are separated from the render queue, with format, codec, resolution, frame rate, range, subtitles, destination, and queue state visible without burying the timeline workflow.
- Across pages, the interface uses a dark neutral canvas, thin separators, small but readable labels, persistent selection cues, and restrained color for track or state meaning. It prioritizes the picture and timeline over large rounded cards.

### Framewise decisions

1. Preserve a conventional multitrack timeline; do not copy Resolve-only pages, branding, terminology for unsupported tools, or proprietary assets.
2. Treat the editing workspace as the primary screen: Media Pool at left with functional thumbnail/list and media-kind filters; large Program viewer with its own transport; compact selection-aware Inspector; resizable full-width timeline with working Select/Trim/Blade modes, snap, track controls, filmstrips and waveforms.
3. Keep AI assistance available as its own collapsible destination. Its conversation must remain separate from technical Inspector parameters, and panel behavior must protect enough width for the viewer and timeline.
4. Use native macOS toolbar and segmented controls, SF Symbols, accessible control names, keyboard equivalents, drag/drop and precise resizing. Keep visible controls implemented or disabled with a clear reason.
5. The editing pass adds operational Selection/Trim/Blade modes (A/T/B), media grid/list and All/Video/Audio filters, caption selection from the viewer and caption lane, and an Inspector header that names the selected item. A live populated Workroo review confirmed actual thumbnail media, the large source viewer and transport, the six visible multitrack lanes, caption blocks and loaded audio waveforms.
6. Finish and visually verify the user-facing editor, project library, New Project flow and first-run setup before adding branding. The Framewise mark belongs in the macOS Dock only; keep it out of the editor, library and setup. The branded launch banner follows after the app screens are accepted.
7. Use actual Workroo footage in visual checks without modifying the source project. Do not claim preview/export parity or editorial success from a static mock or build result.

### 2 December 2026 — Live user-facing screen review

The running Framewise app was inspected with a populated disposable Workroo review project. The Media Pool showed 9 source items with thumbnails, the source viewer loaded an actual interview clip with dedicated transport, and the full-width timeline showed V2/V1/T1/A1/A2/CC with filmstrips, captions and audio waveforms. The A1 waveform completed its asynchronous load during the review. No edit, save or export was performed on this project.

The Project Library showed a centered New Project tile beside the recent Workroo project, then was checked in grid/list modes with search. The New Project sheet exposes project name, frame rate and save location, and states that original media stays in place. The first-run screen was checked with a default folder and optional AI: the no-AI route was prominent, while the recommendation included the model size and hardware/storage detail stayed collapsed. Continue without AI returned the app to its regular editor; no runtime or model was installed and no model was downloaded.

The `⌘N` menu action from the library is now wired to open the same New Project sheet as the visible button, and the duplicate footer shortcut was removed. This code path compiled, but its keyboard behavior has not yet been exercised in the running app. The arm64 Debug build succeeded; the CoreSimulator version warning did not prevent the macOS build. No full regression suite was run during this screen review, and no local screenshot artifacts were saved from these observations.

### 2 December 2026 — Inspector and Mentor together

The running 3024×1728 Framewise window now keeps the contextual Inspector and Editing Mentor in independent adjacent right-side columns. The user can hide or resize either panel without replacing the other; the viewer keeps a minimum width and the multitrack timeline continues across the full bottom. This preserves the editor's own needs while keeping the familiar Resolve hierarchy of media, viewer, Inspector and timeline.

I opened the populated disposable Workroo review project and confirmed the viewer displayed actual interview footage, the timeline retained V2/V1/T1/A1/A2/CC with picture, captions and waveforms, and both right-side panels were visible. I toggled the Mentor off and back on: the Inspector stayed open, both panels returned, and no timeline change occurred. In the transcript list, the timecode column was widened and constrained to one line; the rebuilt app now shows entries such as `00:03.520` without wrapping. No project edit, save, export, model call or source-media change was made.

Arm64 Debug build succeeded with the existing stale-CoreSimulator warning, and `git diff --check` passed. The full regression suite was not run during this visual refinement.

### 2 December 2026 — Caption selection and export entry point

Selecting the first caption moved the playhead to 00:00.800 and updated the contextual Inspector to that caption. The Program view rendered plain white caption text without the black backplate. Its underlying picture showed an AVFoundation “operation could not be completed” state in this disposable review project, so this visual check does not establish caption contrast against footage. Selecting `clip_000.mp4` left the viewer in a preparing state while its media tile remained generic; this appears to be a media-read/preview issue in the review copy and remains undiagnosed.

The Export toolbar action opens the native macOS `Export Video` save sheet with a `.mov` filename and destination. I cancelled without starting an export. The production backend currently uses Highest Quality MOV and writes an SRT sidecar when captions exist; the save sheet does not expose codec, resolution or quality choices. Preserve truthful controls if this surface is expanded; do not present settings the export engine cannot honor.

### Reference material

- DaVinci Resolve 21.1 Reference Manual: [Blackmagic Design manual](https://documents.blackmagicdesign.com/UserManuals/DaVinci_Resolve_21.1_Reference_Manual.pdf)
- Final Cut Pro main window and workspace resizing: [Apple workspace guide](https://support.apple.com/en-in/guide/final-cut-pro/ver2a27194eb/mac)
- Final Cut Pro interface overview: [Apple guide](https://support.apple.com/en-qa/guide/final-cut-pro/ver92bd100a/mac)
- Final Cut Pro keyboard shortcuts: [Apple shortcut table](https://support.apple.com/en-ge/guide/final-cut-pro/ver90ba5929/12.4/mac/26.6)
- Premiere Pro tools and options: [Adobe tools panel](https://helpx.adobe.com/premiere/desktop/get-started/tour-the-workspace/tools-panel-and-options-panel.html)
- Premiere Pro keyboard shortcuts: [Adobe shortcut reference](https://helpx.adobe.com/premiere/desktop/get-started/keyboard-shortcuts/default-keyboard-shortcuts.html)
- Premiere Pro Properties panel: [Adobe workflow guide](https://www.adobe.com/learn/premiere-pro/web/properties-panel-streamline-workflow)
# 2 December 2026 — AI panel conversational density and edit ownership

Live review of the populated Framewise Workroo review project showed a useful three-column editing workspace with the media pool, large viewer, and optional AI panel above the full-width multitrack timeline. The AI panel's always-expanded model, visual review, quality, and performance controls competed with the conversation for vertical space. With no model selected, the setup path also appeared in both the panel body and status area.

The panel now groups model choice, optional visual review, quality preset, and advanced context/inference options in one collapsed-by-default **Editing settings** disclosure. Its summary shows whether AI is optional or names the selected model and quality preset. If installed models exist but none is selected, the status action says **Choose Model** and opens those settings; if none exists, it says **Set Up…**. This avoids directing existing Ollama users through installation. Collapsing these controls visibly increased room for the conversation; expanding the disclosure verified that all prior controls remain available.

The assistant heading now communicates that its plans remain proposals, and the welcome message explicitly says that a project plan does not reach the timeline until the user reviews and applies it. This matches Framewise's editable, user-directed workflow rather than implying a completed autonomous edit. No logo or launch art was added to any app screen.

Observed in the rebuilt arm64 app against actual Workroo footage and its populated multitrack timeline. Build command: `xcodebuild -quiet -project Framewise.xcodeproj -scheme Framewise -configuration Debug -destination 'platform=macOS,name=My Mac,arch=arm64' -derivedDataPath build/DerivedDataUIOverhaul CODE_SIGNING_ALLOWED=NO build` (exit 0; only the existing stale CoreSimulator runtime warning). The project was opened read-only for this visual check; no save/export, AI model operation, or source-media modification occurred. The full regression suite was not run in this pass.

## 2 December 2026 — Timeline selection and contextual Text Inspector

Resolve and Final Cut keep source browsing distinct from timeline playback. Framewise's single-viewer mode now follows that distinction: choosing a timeline clip, title, or caption selects Program automatically; media-pool selection remains available in Source. This prevents a title selection from leaving the one viewer on an empty Source monitor. The Source/Program/Compare selector remains available for deliberate switching.

The populated Workroo layout review showed that the Text Inspector previously kept transcript editing, caption styling, and speech-transcription setup visible alongside a selected title. The Text Inspector now narrows to title text, duration, font, size, position, and backplate controls when a title is selected. Selecting a caption exposes the transcript and caption-style controls; speech transcription appears only when a timeline clip is selected. A project with no selected text or clip now keeps the Inspector focused on the text empty state instead of showing unavailable transcription controls.

Live interaction checks in the rebuilt app confirmed that selecting the title changes Source → Program and leaves only the title section in the Text Inspector. Selecting a caption from the Program preview selected its matching caption in the timeline and changed the Inspector heading; caption transcript/style controls remained visible. The previewed caption rendered as text without a visible black backplate in this project.

The same review also exposed a separate issue: this `Workroo Layout Review` project reports `Unavailable: The operation could not be completed` in Program while its Source monitor displays the interview. The title and caption overlay remain visible on a black Program canvas. This is recorded for focused preview investigation; it is not evidence that the selection/Inspector change caused an engine regression or that all projects fail. Do not save or export the review project to diagnose it.

Arm64 Debug build passed with the existing stale-CoreSimulator warning; `git diff --check` passed. The regression suite was not run. No project edits, saves, exports, model operations, or source-media changes were made. No standalone screenshot artifact was written during this observation.

## 2 December 2026 — New Project entry points and no-selection Inspector

The project-creation code had a setup sheet for project name, frame rate, and save location, but the app-level New Project command still created an untitled workspace directly. That bypassed the Library's clearer setup path. The command now asks the editor to close through its existing save/discard handling, then opens the Library setup sheet; requests made while already in the Library use the same sheet. This prevents divergent first steps without changing project serialization or the edit engine.

In an empty project, the Text Inspector previously repeated the selection instruction and showed language/download controls while transcription was impossible. Those controls are now shown only when a timeline clip is selected. The compact empty state remains available for adding or importing text.

Live verification against the freshly rebuilt arm64 app confirmed that the empty-project Text Inspector shows only “No Text Items” and its guidance, without transcription language or download controls. From that editor, File → New Project presented the project setup sheet while routing through the Library; cancelling returned to the Library. The New Project sheet was also opened from the Library. The unsaved-change save/discard branch was not triggered in this clean-project check and remains to be verified separately.

Both temporary projects used for this interaction check were removed from Recent Projects, and the default project folder was restored to `~/Movies/Framewise Projects`. Their files were kept in the build tree during validation and then removed. Arm64 Debug build succeeded; `git diff --check` passed. No regression suite was run. No user project was edited or saved, and no media, export, or model operation was touched.

## 2 December 2026 — Workspace balance and unified viewer transport

The rebuilt Workroo workspace was inspected at 3024×1728. The media pool occupies about 23% of the width, the viewer 58%, and the Inspector 19%; the timeline spans the full window width and uses about 45% of the client height. These proportions keep footage access, a large viewer, contextual editing, and the multitrack timeline visible together. No panel-size change was justified by this observation.

The screenshot exposed two competing control sets in Source: AVKit's floating player controls over the image and Framewise's dedicated transport row below it. Source and Program now both hide AVKit controls and use Framewise transport. The row provides 15-second backward/forward jumps, frame stepping, play/pause, scrubbing, timecode, and a Program audio meter. Live accessibility checks showed both jump buttons; using forward moved the source time from 00:00.000 to 00:15.000 and backward restored 00:00.000.

The review copy displayed an unavailable-media state in the viewer during this pass. It was closed without saving; the underlying Workroo project and source media were not changed. This remains a separate playback issue and was not addressed as a layout change. Build command: `xcodebuild -project Framewise.xcodeproj -scheme Framewise -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedDataUIOverhaul build` (exit 0; existing stale-CoreSimulator warning). `git diff --check` passed. The regression suite was not run.

## 2 December 2026 — First-run setup fit and action placement

The first-run sheet had vertically growing project-folder and local-AI content followed by the only continue action. It now uses a bounded sheet height based on the display's visible frame, scrolls the setup sections, and keeps the completion action outside the scroll area with a subtle separator. The project folder, reopen-last-project option, recovery status, current hardware recommendation, model download size, and optional-AI explanation were inspected in the live app. The bottom action remained reachable without scrolling on this display. The setup preference was restored after inspection; no project was created and no model was installed or downloaded.

Arm64 Debug build passed with the existing stale-CoreSimulator warning. `git diff --check` passed. No regression tests were run. The current project library and editor remain open in one Framewise instance; the old stale DerivedData preview process was closed before this inspection.

## 2 December 2026 — Editing Mentor Ask/Edit separation

The user-facing AI panel previously opened with a project-edit prompt and mixed project/clip edit proposals into one conversation. Framewise's product direction is now a human-led editor with a local editing mentor. The panel opens in **Ask**, a read-only conversation, and provides suggested questions about cut flow, improvement priorities, and clarity. **Edit** retains the existing project and selected-clip proposal flows, including validation and the user's explicit review/apply step. Each mode keeps a separate conversation history, so advice and pending edit cards do not blend together. Project or selected-clip context remains independently selectable.

The mentor receives a bounded text snapshot: project and sequence summary, track states, media names/durations, up to 24 nearby timeline clips, the selected clip or media, and up to 14 nearby transcript/caption cues. Source paths and raw frames are omitted, and automatic transcript text is labeled unverified. The prompt says no visual evidence is available. Ask responses are cancellable and clearly state that advice does not change the timeline. Model/context settings use Framewise's existing hardware-aware budget; visual-analysis and edit-quality controls are only shown in Edit mode.

The rebuilt arm64 app was inspected with actual footage in the disposable `Workroo Layout Review` project. Ask opened by default, the contextual prompts populated the composer, and switching to Edit displayed the existing review-before-apply project flow; switching back restored Ask and its separate history. The project was not edited, saved, or exported. No model was selected or prompted, no model was downloaded, and no source media changed. This was a visual and interaction check, not a test of answer quality or live inference.

Arm64 Debug build passed with the existing stale-CoreSimulator warning; `git diff --check` passed. The regression suite was not run in this UI pass. No app icon or launch banner work has started; the next visual work remains inside Framewise.

## 2 December 2026 — Native Deliver screen

Resolve's Deliver workspace separates render settings from the file destination and render queue. Framewise's renderer currently exposes a single real-time profile: Highest Quality QuickTime MOV, using the timeline frame rate and the primary video track's dimensions; it burns timeline captions into the movie and writes a companion SRT when captions exist. The toolbar Export action now opens a compact native sheet that presents these actual settings and deliverables before opening macOS's destination picker. It does not display unsupported format, codec, or quality controls. During render it uses an indeterminate progress state because the current exporter does not publish fractional progress; completion names the saved movie and notes the SRT companion.

The arm64 Debug build launched in the app. I opened the sheet on the populated disposable Workroo layout review, checked the frame rate, duration, source dimensions, and caption deliverables, then cancelled back to the editor. No export started and the project was not edited or saved. Export failures are surfaced inline while this sheet is open; closing it returns the existing editor alert to view. `xcodebuild` exited 0; Xcode still reports the existing stale CoreSimulator warning. Regression tests were not run. Follow up by checking the sheet on a smaller display and, when ready, consider engine-supported export profiles and a real render queue before adding more controls. The Dock icon and launch banner remain postponed until the in-app screens are accepted.

## 2 December 2026 — Viewer recovery feedback

While selecting the B-roll source `clip_000.mp4` in the disposable Workroo layout review, the Source monitor first showed “Preparing,” then AVFoundation returned “The operation could not be completed.” A centered recovery card was not visible in the live native-player view, so recovery was moved into the viewer's existing status row: playback failures are summarized as “Preview unavailable,” the detailed system error remains available through help text, and a Retry action is shown for failed or stalled media. Missing sources instead direct the editor to Relink in the Media Pool.

Live interaction verification on the rebuilt arm64 app confirmed the failed state exposes Retry, clicking Retry returns the preview to “Preparing,” and selecting `C0046.MP4` restores “Ready.” The source clip still fails to play; the UI now makes the failure understandable and recoverable but does not repair the media decoding issue. The code also marks a player that remains `.unknown` for eight seconds as taking longer than expected; this separate timeout branch was not observed because this clip reported a failure. No project edits were saved and no export was started. Arm64 Debug build exited 0 with the existing stale-CoreSimulator warning; `git diff --check` passed; no regression suite was run.

## 2 December 2026 — Inspector follows the selected item

The Inspector remembered its last tab. In the populated review project, a B-roll source could therefore be selected while the Inspector still showed the interview's project-wide transcript, which did not match the selected source. On project open or source-media selection, the Inspector now chooses Clip and presents that source's media properties. Selecting a title or caption switches to Text so the relevant wording and style controls are ready. User-selected Color and Audio tabs remain available.

The rebuilt app showed Clip metadata for `C0046.MP4`; selecting `clip_000.mp4` kept the Inspector on Clip; selecting a caption opened the Text tab with that cue selected; selecting `C0046.MP4` returned to Clip. This was a UI-only selection check on the disposable review copy: no timeline edits, saves, exports, or source-media changes occurred. The arm64 Debug build exited 0 with the existing stale-CoreSimulator warning; `git diff --check` passed; regression tests were not run.

## 2 December 2026 — Direct route back to Projects

Resolve keeps project management available through a predictable Home/Project Manager route. Framewise's project library was reachable from the File menu, but the editing toolbar had no visible way back. Added a compact **Projects** toolbar action using the established `closeProjectToLibrary()` flow; that method already asks whether to save, discard, or cancel when edits are pending. The action is named in accessibility/help text and does not add a logo or decorative branding to the app.

On the rebuilt arm64 app, I opened the populated disposable Workroo review project, verified **Projects** in the editor toolbar, clicked it, and returned to the Library. Reopening the listed project restored the editor. The test project was not modified or saved. The unsaved-change branch was not manually exercised, but the button calls the same store method as the existing menu command. Build exited 0 with the existing stale-CoreSimulator warning; `git diff --check` passed; no tests or exports ran.

## 2 December 2026 — Timeline clip contextual actions

Resolve makes common clip operations available at the point of selection through contextual menus. Framewise now offers **Select Clip**, **Split at Playhead**, **Trim End to Playhead**, and **Delete Clip** on a timeline media clip. Split and trim are available only when the playhead lies strictly within that clip, and each action delegates to existing timeline edit operations. This keeps the menu compact and contextual while preserving the established editor engine.

In the disposable populated Workroo review, right-clicking a six-second B-roll clip with the playhead at its start showed split/trim disabled; moving the playhead to two seconds made both available. Selecting the menu's Select Clip action changed selection and updated the Inspector. I did not run a destructive action. The playhead was returned to zero and the project was not edited or saved. The arm64 Debug build succeeded with the existing stale-CoreSimulator warning; `git diff --check` passed; regression tests were not run.

## 2 December 2026 — Title clip contextual actions

Title overlays also have a compact contextual menu with **Select Title**, **Trim End to Playhead**, and **Remove Title**. End-trimming is available only while the playhead lies strictly inside that title; selection and removal use the existing title operations. This mirrors the timeline's media-clip actions while keeping title-specific editing on the title lane.

In the live rebuilt app, the sample title spans 2–6 seconds. At 0 seconds the trim action was disabled; at 3 seconds it was enabled. Choosing **Select Title** selected the title in the Inspector's Text section and moved the playhead to the title's start. I restored the playhead to zero and returned to the Library without removing, resizing, saving, or exporting the review project. The arm64 Debug build succeeded with the existing stale-CoreSimulator warning; `git diff --check` passed; no regression tests were run.

## 2 December 2026 — Selection-aware timeline toolbar

Resolve keeps edit commands available at the timeline and responds to the selected item. Framewise's timeline toolbar now disables **Split** and **Trim End to Playhead** unless a media clip is selected and the playhead is strictly inside that clip. **Delete Selected Item** removes a selected media clip or title and is disabled when neither is selected. Title trimming remains available from its contextual menu, and caption selection does not expose an unsupported delete operation.

Live checks on the rebuilt app showed split/trim/delete disabled with no timeline selection; selecting a six-second V2 clip kept delete enabled while split/trim remained disabled at its start; moving the playhead to two seconds enabled split/trim; returning it to zero disabled them again. Selecting the title switched the Inspector to Text and enabled the delete item. No destructive command was invoked. I returned the playhead to zero and the project to the Library. Arm64 Debug build passed with the existing CoreSimulator warning; `git diff --check` passed; the regression suite was not run.

## 2 December 2026 — Caption lane at overview zoom

At Fit zoom, the populated Workroo timeline showed hundreds of orange caption labels compressed into a nearly continuous text band. The previous 32-point minimum width extended each caption beyond its actual duration and caused overlaps. Caption blocks now use time-based width with a 4-point minimum, and render text only when at least 58 points are available. The entire cue remains available in accessibility text and hover help, and the compact block still selects the cue and moves the playhead. At the normal 18 px/s zoom, labels appear inside clips that have room; at Fit, the lane remains scannable without reducing caption selection access.

The running arm64 app confirmed both states on the disposable Workroo review project. The project was not edited or saved, and no export or AI request occurred. Debug build passed with the known stale-CoreSimulator warning; `git diff --check` passed; the regression suite was not run. This is an in-app readability improvement; Dock icon and launch banner remain later work.

## 2 December 2026 — Compact Inspector and Mentor dock

At narrower editor widths, keeping Inspector and Mentor side by side squeezed the viewer and media browser. When both panels are enabled below 1,320 points, they now occupy one resizable right dock with persistent **Inspector** and **Mentor** tabs. At wider widths the existing side-by-side layout remains. Closing Mentor leaves Inspector available; reopening AI Assistant from the toolbar selects Mentor. This preserves the full-width timeline and both panel workflows while giving the central viewer more room.

On the rebuilt arm64 app, I verified both tabs, the compact dock, hiding Mentor, and reopening it from the toolbar against the populated disposable Workroo review project. No project edits, save, export, or AI request occurred. Build and `git diff --check` passed with the existing stale-CoreSimulator warning; regression tests were not run. The selected sample clip still reports Preview unavailable, a separate media-preview issue.

## 2 December 2026 — Plain-text caption presentation

The existing populated project stored the old default caption style as a black backplate at 72% opacity, which matched the user's screenshot. New projects already defaulted to a transparent backplate, but opening version-1 projects preserved the old bar. Project schema version 2 now migrates only that exact legacy default to transparent; custom backplate colors remain unchanged. Caption text gets a subtle dark shadow in both the live monitor and rendered overlays, while **Show Backplate** keeps the optional plate available in the Text Inspector.

I opened an isolated, disposable copy of the Workroo interview project containing the legacy style. The first view came from the pre-build app process and still showed the bar; after relaunching the rebuilt app, the Inspector reported Schema v2 and **Show Backplate**, and the Program viewer showed the caption alone with a soft text shadow over the image. The project copy was left unsaved. No original project, source footage, or export was changed. Arm64 Debug build and `build-for-testing` passed; the focused `xcodebuild test -only-testing:FramewiseCoreTests/TimelineTests` invocation failed to start an XCTest worker after about 197 seconds and was stopped, so test assertions remain unverified. This is an in-app caption correction; the Dock icon and launch banner remain later work.

## 2 December 2026 — Direct color controls

Resolve exposes correction values as direct parameter controls, so Framewise's per-clip exposure, contrast, and saturation Inspector has continuous native sliders instead of repeated nudge buttons. The controls expose the supported ranges (−2 to +2 EV, 0.5 to 1.5 contrast, and 0 to 2 saturation), show the selected value with a compact monospaced readout, and group a drag into one undoable edit. Slider movement debounces Program-preview rebuilds; a recovery checkpoint is scheduled only when the gesture commits. Existing renderer and project persistence remain in use.

On the rebuilt arm64 app, the Color tab showed one visible label per parameter and enough room for readable sliders and values. Dragging Exposure from 0 to +1.06 EV enabled Undo. Undo restored the original exposure, contrast and saturation values and left the review project unsaved; no export or model request occurred. The review copy's selected B-roll preview still showed “Preview unavailable.” `xcodebuild` succeeded and `git diff --check` passed; the existing stale-CoreSimulator warning remains, and no regression tests were run. Continue checking the rest of the in-app workflow before designing a Dock icon or launch banner.

## 2 December 2026 — Linked audio volume fader

Resolve's audio Inspector uses direct level controls with readable numeric feedback. Framewise's Audio Inspector now uses the same familiar continuous-control pattern: a labeled native fader adjusts the selected audio clip and its linked audio together, from −60 dB to +12 dB. At the mute endpoint the value is shown as −∞ dB. The existing loudness normalization and fade actions remain available; the target label now sits above its segmented choices, which prevents the word from wrapping vertically in the compact panel.

The volume drag updates the preview with a short debounce and is grouped into one undoable edit and one recovery checkpoint on release. An unchanged gesture restores the original dirty state instead of creating a no-op history entry. In the disposable Workroo review, the fader changed linked interview audio from +0.0 to −6.0 dB; Undo restored +0.0 dB. The live screenshot showed the fader, horizontal loudness targets, Analyze & Normalize, fades, and Quiet-Pause Review in the Inspector. The fixture was not saved or exported. Arm64 Debug build succeeded with the known stale-CoreSimulator warning and `git diff --check` passed; no regression suite was run. Continue the in-app refinement first; logo work remains Dock-only and the launch banner remains later.

## 2 December 2026 — Direct transform controls and selection-preserving history

Resolve's Inspector exposes image parameters as direct numeric controls. Framewise's video Clip Inspector now follows that pattern with sliders for scale, horizontal and vertical position, opacity, and uniform crop, plus explicit Center Position and Reset Crop actions. Scale is logarithmic so 100% remains usable across the existing 10–1,000% range; the other sliders cover the current engine's complete ranges. Each drag updates preview with a short debounce and creates one undo item and recovery checkpoint when released.

Live editing exposed a related interaction issue: Undo and Redo deselected a still-existing timeline clip. History restoration now retains clip, title, caption, and marker selection when the corresponding ID exists in the restored project, and clears only IDs that are absent. In the disposable Workroo review, changing horizontal position from 0% to +25%, Undo to 0%, and Redo to +25% all left the V1 clip selected in the Inspector. I undid to 0% and discarded the fixture's temporary unsaved changes; the project was not saved or exported. The selected B-roll preview remains unavailable in this fixture. Arm64 Debug build succeeded with the known stale-CoreSimulator warning; `git diff --check` passed; no regression suite was run. Continue the interior review before the Dock-only logo and launch banner.

## 2 December 2026 — Title controls and interior-first sequence

The Text Inspector's title size and vertical placement were previously changed through repeated “Text −/+” and “Move Up/Down” buttons. They now use direct bounded sliders, matching Resolve's parameter-first Inspector behavior and Framewise's own Color, Audio and Clip controls. A drag is grouped into one undo item, previews are debounced, and a recovery checkpoint is scheduled on commit. Existing renderer bounds and project format are unchanged.

The first live check revealed that the title and clip blocks carried a button trait but no explicit primary accessibility action. They now activate the same selection callback as pointer clicks. On the rebuilt arm64 app, selecting the title opened its Text Inspector; the size slider changed 4.5%→6.0% and Undo restored 4.5%, while vertical position changed 26%→38% and Undo restored 26%. The review-only edits were discarded; no project was saved or exported. Build and `git diff --check` passed with the existing stale-CoreSimulator warning. The future mark belongs on the Dock only; finish the in-app experience before designing it, then build the launch banner.

## 2 December 2026 — Caption style controls

The Caption Style Inspector now uses continuous sliders for text size (2–12% of frame) and distance from the bottom of the picture (2–20%), in place of text nudge buttons. This matches the title Inspector's direct parameter controls. A drag debounces preview refresh and creates one undo item and recovery checkpoint; switching selection, Undo/Redo or committing another project edit flushes the gesture. The transparent backplate default remains, with **Show Backplate** and color choices still available.

On the rebuilt arm64 app, the selected Workroo caption's size changed 4.5%→6.0% and bottom margin 5.5%→8.0%; Undo restored each original value. The screenshot showed the complete Text Inspector controls and optional backplate. The review edits were discarded and no project was saved or exported. Build and `git diff --check` passed with the existing stale-CoreSimulator warning; no regression suite was run. The next work remains inside Framewise; the future mark is Dock-only, then a launch banner after the app screens are accepted.

## 2 December 2026 — Preview caption selection

Clicking a caption in Program selects the matching transcript cue and corresponding caption-lane item. I verified this in the populated Workroo review at 0.8 seconds: the Inspector changed to the matching transcript cue and the timeline highlighted the caption block. No project edit, save, or export occurred. The source preview remained unavailable, so this verifies the caption selection interaction rather than footage playback.

## 2 December 2026 — Project opening and preview media recovery

The native `Open Framewise Project` picker opened with the normal macOS sidebar and file list. Cancel returned to the project library, and double-clicking the recent Workroo Layout Review item opened its populated multitrack workspace. A fresh isolated arm64 build also opened the same disposable project through the file picker.

The active Program preview identified `clip_000.mp4` as unreadable, but the toolbar previously offered only Retry and directed recovery back to the Media Pool. The viewer now matches the filename reported by the preview error to a known project asset and places a direct Replace/Relink action next to Retry. The action opens the native file picker for that asset and continues through the existing validated `EditorStore.relinkMedia` path, preserving timeline edits and source-range checks. A live check confirmed the accessible action names `clip_000.mp4` and opens its native picker; the picker was cancelled without choosing a file. The final build also makes the picker title agree with Replace versus Relink based on the file's current presence, though that last label adjustment was build-verified rather than reopened in the live app. No project edits, saves, exports, model requests, or media relinks occurred.

The review fixture remains unable to preview `clip_000.mp4`; this pass improved recovery discoverability and did not diagnose or alter the media itself. An Apple Silicon Debug build and `git diff --check` succeeded; Xcode still prints its stale CoreSimulator warning. The full regression suite was not run. Branding remains queued after the in-app screens are accepted; the icon is Dock-only.

## 2 December 2026 — Live caption migration and manual-first assistant

I reopened an isolated copy of the existing version-1 Workroo review project in the rebuilt arm64 app. The project stored the former default black caption plate at 72% opacity. With V2 hidden temporarily so the interview source was visible, the Program monitor showed the caption as text alone over actual footage, with only a soft text shadow. This confirms the version-1 migration to the transparent style in the running app, not just in model defaults. **Show Backplate** remains available as an explicit styling choice.

The same editor session showed the assistant's manual-first no-model state: read-only guidance is clearly labeled, the message action is disabled until a local model is selected, and manual editing remains available. The project was returned to the Library with **Discard Changes** after restoring V2 visibility; no edit was saved, no export ran, no model was selected or queried, and the temporary app window was closed. Dock branding remains queued until the interior screens are accepted.

## 2 December 2026 — Save prompt and project reopening

To verify the Save branch without touching the review fixture, I copied it to a disposable `.frameproj` inside `build/`, added a marker, and returned to the Library. Choosing **Save** in the unsaved-changes dialog saved and closed the project. Reopening its recent-project card restored the marker in the timeline; the saved schema-v2 file also contained the marker's ID, name, and frame. I removed only this test project's Recent Projects entry, closed its window, and deleted the temporary copy. The original project and source media were unchanged. This confirms the explicit Save-and-reopen path; it does not retest crash recovery or export.

## 2 December 2026 — Relinking a missing media item

I used a disposable copy of the populated Workroo review and selected its unreadable `clip_000.mp4`. The Program viewer's **Replace source for clip_000.mp4** action opened the native file picker with the correct asset named in the title and help text. Choosing the readable `/Users/sasen/Documents/Camera/Sony/Workroo/Videos/C0046.MP4` produced the confirmation “Relinked to C0046.MP4” and changed the selected media-pool item and existing V2/A2 placements to the replacement source. Both timeline placements remained at frame 0 for 150 frames (six seconds), confirming the existing edit was preserved. The preview still reported “Building preview” in the screenshot captured immediately after the confirmation, so this check verifies source replacement and timeline preservation, not successful playback after relinking. I discarded the change, removed the disposable project from Recent Projects, closed the isolated app, and deleted only the test copy. The original project and footage were untouched.

The Save and Discard branches of the unsaved-change prompt have now both been exercised on disposable projects. Save/reopen restored a marker; Discard left the temporary relink unapplied. The Cancel branch of that prompt and crash-recovery restoration remain unverified.

## 2 December 2026 — Resolve 21 full-application walkthrough and Framewise workspaces

I inspected Resolve 21's Local Project Manager and each page in the installed application: Media, Cut, Edit, Fusion, Color, Fairlight, and Deliver. This was a read-only review of the existing Workroo project and footage. I did not change or save that Resolve project, and I did not start a render.

- **Project Manager:** Local/Network/Cloud locations, a dense thumbnail grid, project selection, and distinct New Project, Import, Open, and Export actions establish the entry point. Framewise's library already supports recent-project thumbnails, search, sort, grid/list, and a separate New Project setup flow.
- **Media:** Resolve places storage/bin navigation beside a media pool, source viewer, and metadata. Framewise Media now gives the thumbnail browser, source/program viewer and transport, and source metadata/relink actions their own balanced layout.
- **Cut:** Resolve prioritizes source/program comparison and rapid assembly with an overview and detailed timeline. Framewise Cut opens compare viewing beside the browser and retains its editable timeline, while the conventional multitrack engine remains intact.
- **Edit:** Resolve's media/effects area, large viewer, contextual Inspector, and compact multitrack timeline remain the primary reference. Framewise Edit preserves the existing populated multitrack view behind the six-page navigation.
- **Fusion:** The inspected page centers on a node graph, with node tools, viewer, Inspector, and keyframe/spline controls. Framewise has no node-compositing engine, so no Fusion imitation or nonfunctional page was added.
- **Color:** Resolve presents clip selection, viewer, node graph, grading controls, and scopes. Framewise Color focuses the picture viewer, routes existing exposure/contrast/saturation controls into the Inspector, and keeps a picture-focused timeline. It does not claim node grading or scopes that Framewise cannot render.
- **Fairlight:** Resolve emphasizes audio tracks, mixer channels, faders, meters, and processing. Framewise Audio gives its existing track mute controls, clip level/fades/normalization, waveforms, meters, and audio-focused timeline a dedicated layout; it does not expose unsupported Fairlight processors.
- **Deliver:** Resolve uses format/profile settings and a separate render queue. Framewise Deliver presents only the renderer's supported MOV/SRT behavior, project frame rate/duration, and real export action. No fictitious codec options or queue are shown.

Framewise now has six distinct workspace compositions: Media (browser/source/metadata), Cut (source/program comparison and assembly), Edit (the existing full multitrack editor), Color (picture Inspector and picture timeline), Audio (mixer and audio timeline), and Deliver (supported render summary and export). Bottom navigation persists the chosen workspace; `⌘⇧1…6` switches pages. Existing project model, preview/export path, media services, Inspector controls, and timeline operations are reused.

The arm64 app was built and each workspace opened against the populated Workroo review copy. I checked Media thumbnails and source selection, Cut compare viewers, Color Inspector routing, Audio mute/meter/waveform controls, Deliver's native export action (then cancelled), and the full Edit timeline. I did not save, export, relink, or request an AI edit on the review fixture. Compact clips now hide filename and waveform labels until there is room, to avoid crowding at overview zoom; that last threshold is build-verified and still needs a fresh live screenshot.

Verification: the arm64 Debug build succeeds. The last full regression run reports **173 passed, 1 failed out of 174**. The remaining failure is `ProjectEditorialAgentTests/productionReviewAppliesOpeningCorrectionAndRequiresReinspection()` with `The agent finished without creating a compiled rough cut`; it is in the existing editorial-agent path, not the workspace UI. The two version-1 caption migration test fixtures were corrected to create their temporary directories. `git diff --check` passes. Continue the interior Library/New Project/setup/preferences/Mentor pass before Dock icon and launch banner work.

## 2 December 2026 — Native Preferences window

Resolve's application and workspace controls are discoverable through the native macOS menu bar as well as in the editing pages. Framewise previously had no Settings scene, even though its project-folder, timeline, and AI-quality preferences existed across first-run setup and the Mentor.

Framewise now has a native **Settings…** menu item and a three-tab Preferences window. **General** shows and changes the real project save folder, startup reopening choice, and recovery status. **Editing** controls the existing global timeline snapping and zoom settings, plus the default frame rate used by the next New Project sheet. **Local AI** shows the selected model, opens the existing consent-based model setup, and exposes the same quality preset, context, token budget, and deeper-review settings already consumed by the AI workflow. These controls bind to the existing UserDefaults keys; no parallel preferences or hidden model downloads were added.

I verified the Settings menu entry and opened all three tabs in the running macOS app. The project folder and startup toggle were visible in General; Editing showed snapping, zoom and 25 fps; Local AI showed the current no-model state and Balanced preset. The visual pass caught a zoom label that truncated 1.72 to 1; it now rounds to 2 px/s. I opened the existing local-AI setup sheet from Preferences, confirmed it reported the current 16 GB machine and its recommended model/download size, then closed it with Done. I did not download a model or change the project folder, AI model, or saved editing preferences.

The arm64 Debug build succeeds. Full regression remains 173/174: only `ProjectEditorialAgentTests/productionReviewAppliesOpeningCorrectionAndRequiresReinspection()` fails with the existing mock-agent “finished without creating a compiled rough cut” response. No new preference-specific test was added. The setting-to-New-Project default-frame-rate path is source-verified; a changed-preference sheet check remains a useful follow-up.

## 2 December 2026 — Project Manager and New Project setup

The library now uses the available window width for its project grid, identifies itself as the **Project Manager**, and includes a real thumbnail-size slider alongside search, sort, and grid/list view. Recent project cards and rows show details read from each saved project: source count, timeline clip count, sequence rate, duration when present, and recent activity. The New Project card explains the sequence-and-footage setup action.

New Project is now a two-column setup surface for project name, sequence frame rate, save folder, and optional starting footage. Its Add Footage picker accepts video and audio, supports multiple selection and removal before creation, and passes selected files to the existing media-import path after the new project opens. Original files remain in place; project naming, duplicate-file checks, save format, and frame-rate choices use the existing project repository and model.

The built app was visually inspected on the populated recent-project library and the New Project sheet. The new screen displayed the saved Workroo thumbnail and the sequence/folder/media controls. The native file picker opened with video/audio filtering and the expected prompt, but its accessibility bridge timed out after opening, so file selection and post-create import were not claimed as visually verified. No project was created, no media was selected/imported, and no existing project was changed.

The arm64 Debug build succeeds. Full regression reports 173 passed and the same 1 existing failure of 174: `ProjectEditorialAgentTests/productionReviewAppliesOpeningCorrectionAndRequiresReinspection()` returns before producing a compiled rough cut. Xcode continues to emit its stale CoreSimulator diagnostic while building the macOS target. The next live checks are a harmless New Project cancel path and, in a disposable project under `build/`, import of a selected video without touching the Workroo review project.

## 2 December 2026 — AI Mentor context and navigation

The Mentor now makes its subject visible before answering. In clip scope, a compact filmstrip shows the selected shot beside its source name, track, and timeline range, with a Go action. In project scope, a project card summarizes the title, source/video/transcript counts, and sequence duration. This follows Resolve's convention of keeping the selected editorial object and its metadata close to the tool working on it, without turning advice into an edit.

Timeline timecodes in Mentor replies are linkified and seek the current playhead when activated. The target is clamped to the sequence bounds. This is navigation only; it does not create an edit or change project state. The exact timeline-link interaction still needs live verification.

The arm64 Debug build succeeds and the full suite remains 173/174. The one failure is the known `ProjectEditorialAgentTests/productionReviewAppliesOpeningCorrectionAndRequiresReinspection()` mock-agent response that exits without a compiled rough cut. The current app instance became unresponsive after a native New Project media picker opened, so neither Mentor interaction was claimed as visually verified. No media was selected or imported, no project was created or edited, and no export occurred. The implementation is in `Sources/FramewiseApp/InspectorPanel.swift`.

## 2 December 2026 — Media Pool thumbnail states

Direct review of the running app showed that the Workroo split clips had no media-pool thumbnails while the same source played correctly in the Source monitor. The saved path in the Inspector was readable; `ffprobe`, `ffmpeg` at the thumbnail sample time, and a standalone AVFoundation image-generator probe also succeeded. The application's Retry Thumbnail action, however, returned to its failure state.

The shared thumbnail decode is no longer cancelled when a SwiftUI card task disappears, because the same frame can be consumed by both the media browser and timeline. Media cards now show loading progress and a plain “Thumbnail unavailable” fallback after a confirmed failure. This is intended to remove cancellation races and give the browser a clearer loading/error state. The code change is in `Sources/FramewiseApp/TimelineThumbnailRepository.swift` and `Sources/FramewiseApp/EditorWorkspace.swift`.

The arm64 test build succeeds and 173/174 tests pass; the only failure is the known editorial-agent test fixture that exits without a compiled rough cut. The running app used for the observation predates this change, so the new fallback and thumbnail recovery are not visually verified yet. No edits, saves or exports occurred during the source-media inspection.

## 2 December 2026 — First-run setup

The setup screen has two explicit stages. The first establishes the project home and a few real editing defaults: save folder, default sequence frame rate, startup reopening, and the existing recovery status. The second handles local AI as an optional setup, preserving model discovery, the hardware-based recommendation, download size and disk-space detail, reuse of a compatible installed model, and a confirmation before installation.

This uses an editor-style left rail and dense right-hand task surface. It avoids placing a large AI form beside project settings, makes the manual-editing path visible at both stages, and reuses the same saved frame-rate preference already consumed by New Project. The left icon is an interface affordance only; no Framewise logo has been added inside the application. The Dock identity and launch banner remain deferred.

The new build succeeds on arm64. The full suite reports 173/174, with the existing editorial-agent fixture failure. I launched a separate-bundle `Framewise Setup Review` copy and inspected both steps through Computer Use. The Project home showed the save-folder path, 25 fps default, startup toggle and recovery state. Local AI showed Ollama availability, the 16 GB memory tier, Qwen 3.5 4B with a 4 GB download, alternative-model and storage disclosures, and the explicit download confirmation. I canceled that confirmation. No production preference or project was changed, no model was downloaded, and the isolated app was closed without finishing setup.

## 2 December 2026 — Cut, Color, Audio and Deliver live review

The arm64 rebuild was opened as an isolated `Framewise Review` copy on a disposable Workroo review fixture. Cut presented the source/program compare area, dedicated transport, compact Quick Edit bar (Append, Split, Dissolve, Track, Undo/Redo), and the full multitrack timeline. Color presented a picture-focused timeline; selecting the interview shot exposed editable per-clip Exposure, Contrast and Saturation controls plus Reset Clip Grade. Audio replaced the picture lanes with A1/A2 audio tracks and mixer rows, mute state, meters/waveform identity and the selected clip's volume/loudness controls. Deliver showed the actual export summary (QuickTime MOV, current quality, rate, size and duration, burned captions, optional SRT) with the supported Export Video action. No export action was invoked.

The review copy could open the project structure but macOS did not grant that ad-hoc-signed bundle access to the referenced source media. Its viewer therefore reported unavailable media and its pool thumbnails were placeholders. This is an isolated-copy privacy limitation, not a verified failure of the installed Framewise build. No TCC setting was changed and no source file or project was altered. The live-preview composition change was independently verified by `livePreviewKeepsReadableBaseTrackWhenAnOverlayIsOffline`, which confirms that a readable base track remains available when an overlay cannot be opened; rendering/export continues to use strict media validation. A real installed-app playback comparison remains outstanding.

These observations support the current six-workspace structure: use different tasks and track layouts for Cut, Color, Audio and Deliver while keeping the program viewer and navigation predictable. Framewise only exposes the color and audio operations its renderer implements; no fake node graph, scopes, codec presets or render queue were added. The app build succeeds. The direct core test bundle ran 173 tests with 172 passing and one existing editorial-agent failure (`productionReviewAppliesOpeningCorrectionAndRequiresReinspection`, “finished without creating a compiled rough cut”); see `guide.md` for the exact result and next steps.

## 2 December 2026 — Resolve 21 full application walkthrough and shell implementation

I inspected the installed Resolve 21 application through Computer Use, using its open Workroo project only as read-only context. I visited the page switcher in order: Media, Photo, Cut, Edit, Fusion, Color, Fairlight, and Deliver. I also opened Project Manager, the New Project sheet, and Preferences. I cancelled the New Project sheet and closed Preferences with Cancel. No Resolve project was changed, saved, or rendered.

### Whole-application findings

- **Project Manager:** Local/Network/Cloud is the top-level library choice; the local project browser has separate grid/list modes, search, sort, zoom, folder management, and clear Import, Export, New Project, Open, and Close actions. The New Project sheet keeps a project name and media location in a small focused form. Framewise is local-only, so its Project Manager should stay explicit about local projects rather than display nonfunctional Network/Cloud tabs.
- **Page navigation:** Resolve's persistent bottom bar orders Media, Cut, Edit, Fusion, Color, Fairlight, Deliver, then Home. The active page is marked with a narrow bright underline; the page icons and bottom placement remain stable while the page-specific interface changes. Framewise omits Fusion because it has no node compositor, combines Resolve's Fairlight purpose into Audio, and keeps Deliver; its six supported destinations are Media, Cut, Edit, Color, Audio, Deliver.
- **Media:** storage/bin navigation, media thumbnails, a source viewer and metadata remain visible together. Clip logging/transcription, proxy handling, relink, audio meters, and waveform inspection are available in the page-specific toolbar/panels. A source selection drives the viewer and metadata without being mistaken for a timeline selection.
- **Cut:** the large central viewer dominates, with a compact edit-operation bar and a fast timeline above a more detailed timeline. The exposed actions prioritize Smart Insert/Append/Overwrite/Place on Top, then trim/split/dissolve. Framewise keeps one editable multitrack timeline rather than adding a second overview that would consume space without a matching engine feature.
- **Edit:** the page exposes media/tools, viewer, Inspector and the full multitrack timeline. The Inspector has context tabs and collapsible parameter groups; the timeline toolbar stays close to the ruler and track headers. This remains the main Framewise editing layout.
- **Fusion:** node graph plus viewer, Inspector and keyframe/spline regions. This workflow is specific to a compositing graph; adding its visual shell without a real node model would be misleading, so Framewise does not imitate it.
- **Color:** viewer and clip selection sit above grading controls; node graph and scopes occupy distinct regions. Framewise only uses its implemented per-clip exposure, contrast and saturation controls. No node controls or scopes are claimed.
- **Fairlight:** track editing, waveform display, a wide mixer with per-track faders, meters and bus-level tools define the page. Framewise Audio should foreground its supported tracks, mute, level, normalization, fades, waveform and meter features; unsupported EQ/compression/sends stay absent.
- **Deliver:** the page separates output settings, viewer/timeline preview, and a render queue. Format, codec, resolution, rate, quality and subtitle export options are visible, with Add to Queue distinct from Render All. Framewise's current export engine supports a narrower set, so its Deliver page reports only true MOV/caption/SRT behavior and does not show a fake queue or codec selector.
- **Preferences:** the Memory and GPU panel showed 16.0 GB system memory, a 12 GB Resolve budget, an 8 GB Fusion cache budget, and Auto GPU/Neural Engine selection on Apple M5. Other preference category labels were visible but not selectable in this current state. I did not change or save anything. The hardware panel reinforces that Framewise should keep local model and media controls distinct, bounded, and safe for unified-memory pressure.

### Framewise comparison and implementation

The live Framewise screenshot showed a capable populated editor, but its toolbar/title treatment used the wide macOS capsule presentation and its page strip was absent from both the screenshot and accessibility tree. This is an older running process and is not evidence about the newly built source. The editor's six page implementations already exist in the current checkout; the gap in this pass was a more explicit, consistent studio frame around them.

The implementation now gives all editing pages a shared graphite token set (`canvas`, `chrome`, `panel`, `raisedPanel`, `control`, `separator`) with Framewise's sea-glass selection accent. The native window uses the compact unified toolbar style. The bottom page bar now emphasizes the supported six-page order, names each page, shows its existing shortcut number, indicates the current page with a thin accent line, provides a direct Project Manager return, and reports frame rate and sequence duration. Accessibility labels/hints and the existing `⌘⇧1…6` menu bindings remain. Project/library, Inspector, mentor dock, and first-run setup backgrounds have begun using the same tokens. The editing engine, file format, media paths and project data were not changed.

**Verification status:** arm64 Debug app build passed after extracting each workspace page button into a small SwiftUI component. The build still prints the machine's known stale CoreSimulator diagnostic; it does not affect the macOS target. The direct full `FramewiseCoreTests.xctest` run completed with **174 passed and 1 failed of 175**; the sole failure is the pre-existing `ProjectEditorialAgentTests.productionReviewAppliesOpeningCorrectionAndRequiresReinspection()` mock-agent fixture, which exits before a compiled rough cut. It is unrelated to the SwiftUI changes. Live screenshots/interactions of the rebuilt process remain pending because the open app instance is older than the build; it was not terminated or replaced, and its project was not edited or saved.

## 2 December 2026 — Resolve-informed Color and Audio desks

The Resolve tour showed that Color is organized around shot selection, a program viewer, grading controls, and the picture timeline, while Fairlight gives the audio tracks and mix review their own working area. Framewise previously sent both Color and Audio through the same generic viewer/right-panel/timeline builder, which changed the controls but left the page composition largely unchanged.

The Color page now has a lazy, thumbnail-based shot browser built from actual enabled and disabled video clips in the current timeline. Each row displays the source filmstrip over its trimmed source range, source name, picture track, sequence start, duration and missing/disabled state. Selecting a row calls the existing `EditorStore.selectClip`, so it updates the real selection and seeks the program monitor. The central monitor remains the largest region; the existing supported Exposure, Contrast and Saturation controls sit in a resizable grade panel, above a resizable picture-focused timeline. Thumbnails reuse the shared 64 MiB cache and maximum-two concurrent decoder limiter; no separate analysis or rendering path was added.

The Audio page now has a persistent left track console, center program monitor and transport, right contextual Inspector, and an audio-focused full-width timeline. Track rows select the first existing clip on that track and mute/unmute through the existing store action. The bus meter is the actual program meter, and selected clip gain/normalization remains in the existing audio Inspector. Framewise does not present Resolve-like per-track faders, EQ, compression or sends because those effects are not implemented. Unsupported Fusion nodes, Color scopes and render queue controls remain excluded for the same reason.

This is a source/build-verified layout change; the currently open app process predates it. No extra window was opened, and no user project, timeline or source file was modified. Arm64 app and test targets build successfully. The full test bundle reports **174 passed, 1 failed of 175**; the sole failure is the already documented editorial-agent mock test `productionReviewAppliesOpeningCorrectionAndRequiresReinspection` (it ends before creating a compiled rough cut). `git diff --check` passes. A rebuilt-process screenshot and pointer/keyboard review remain required before calling the visual redesign accepted.

## 2 December 2026 — Deliver status and live media-state review

The Deliver sheet now uses the same restrained graphite panel surfaces and sea-glass accents as the editing workspace. Its Video and Deliverables sections still report only the actual QuickTime MOV, highest-quality render, sequence rate, timeline duration, burned captions and companion SRT behavior. During rendering it reflects the editor's real status string and profile; after completion it offers **Show in Finder** for the actual output file. No percent progress, codec chooser, queue or render control is shown because the export service does not provide those capabilities. Errors, in-progress work and successful completion use distinct labeled states.

The first inspection of the review fixture had a stale-path conclusion. On the rebuilt app, the Inspector shows the cutaway path under `/Users/sasen/Documents/Edits/Workroo/assets/video/clip_000.mp4`; filesystem metadata confirms the clip path exists and reports a nonzero size. A short direct byte read hung, and `ffprobe` returned interrupted-system-call errors for three sample cutaways. In the app, the interview remains viewable while the cutaway tiles say “THUMBNAIL UNAVAILABLE” and Program reports that eight video layers could not be loaded. The exact read/decode failure is not established; do not label the sources absent or infer that the thumbnail renderer is broken until a readable local copy is tested.

The arm64 Debug build was relaunched. The rebuilt Project Manager showed the New Project tile and the review project; opening it showed the existing Media, Edit and Deliver compositions. In Edit, the detailed timeline recovery strip is amber and clickable, the persistent workspace status reads “Media unavailable” in amber, and the viewer identifies the unavailable program layers. Deliver shows the project profile, a clear relink warning and an `Export Video…` button that is disabled while those layers cannot be read. Its “Open Media to Relink” action switched to Media without changing the project. No file was relinked, no timeline edit was made, and no export or save was started. The app was returned to Project Manager.

Arm64 Debug build passed with the known stale CoreSimulator warning; `git diff --check` passes. No test was rerun for this SwiftUI-only change. The previous full core-suite result remains **174 passing, 1 existing editorial-agent mock fixture failing** (`productionReviewAppliesOpeningCorrectionAndRequiresReinspection`, which exits before creating a compiled rough cut). The next visual investigation is to reproduce the cutaway read/decode behavior using a known-readable local clip in a disposable project, then confirm whether the fixture paths require relinking or have an unsupported media/decode issue.

## 2 December 2026 — New Project media drop target

The empty Starting Media area in the New Project sheet is now a clear video/audio drop target, with a dashed outline and a visible “Release to add footage” state while a compatible item is dragged over it. The existing native Add Footage picker remains available. Both paths share UTType checks for video/audio and standardized-path de-duplication, so unsupported files and repeated drops do not silently enter the new project. The setup still imports the chosen sources into the Media Pool only after project creation; it never moves or automatically edits the original media.

On the rebuilt app, the native picker selected `C0038.MP4` from the user's Workroo footage folder and displayed it as one pending source item. Cancel returned safely to Project Manager with no project created. The Finder window used for this check was closed afterward, and the app was left in Project Manager. The real Finder drag-and-drop gesture has not yet been exercised; the drop target's code path is build-verified, while the picker and cancellation path are visually verified. No existing project, source media, Resolve project, or saved preference was modified.

## Live Framewise workspace pass — 2 December 2026

Inspected the rebuilt app's Cut, Color, Audio and Deliver pages against the Resolve page tour above. Bottom navigation remains persistent and each page changes its information architecture: Cut has source/program/compare viewers and quick assembly controls; Color has a shot browser and primary-grade Inspector; Audio has a track mixer, audio-focused timeline and clip Inspector; Deliver has an export summary and missing-media recovery path. The available export profile reports QuickTime MOV, highest quality, 25 fps, 4K, burned-in captions and SRT instead of displaying unsupported codec or queue controls.

The Workroo review project has eight cutaway sources that Framewise currently cannot read. The missing-picture warning appears in the viewer and Deliver page, and export remains disabled. I left the project and source media untouched. The live Cut toolbar also surfaced a mismatch between the A/T/B hints and SwiftUI's default Command modifier. The timeline now handles those keys only while its own focus is active: after timeline interaction, A, B and T each select the expected tool; with Media Search focused, typing `b` enters text and leaves the selected tool alone. Arm64 Debug build and `git diff --check` pass. This focus boundary follows the Resolve editing convention while protecting normal text entry.

## 2 December 2026 — Relink and caption migration findings

The live Workroo review exposed a reproducible media-recovery path. After using Framewise's native relink panel on the disposable copy, the Source viewer became Ready for the interview and then for `clip_000.mp4`; retrying its tile produced an actual thumbnail. The Program viewer could load its base interview while reporting the other seven picture layers as unavailable. The saved project references those files under the Workroo assets folder, but successful recovery of one source is not evidence that the other seven resolve. Keep them clearly flagged and require explicit relinking.

The app previously retained failed thumbnail results keyed only by path and sample time. A relink can leave the path unchanged while changing whether a reader can open it, so a stale failure could survive a successful relink. Framewise now advances a per-path cache generation on relink and ignores older in-flight decode results. Successful thumbnails use the 64 MiB image cache and are not retained in the auxiliary invalidation set; only failed retry-suppression keys remain there.

The visible caption in the review had a semi-transparent black plate. Since that plate was the version 1/2 default rather than an intentional user choice, schema 3 converts that exact legacy default to transparent caption background on open; custom opacity is retained. This produces the requested text-only caption while preserving explicitly styled backgrounds. The migration has focused tests; rebuilt-process viewer confirmation is still pending.

## 2 December 2026 — Program preview composition verification

The first rebuilt Program screenshot showed the interview image reduced to a small upper-left region when previewing a 3840×2160 source. The viewer container and Source monitor were correctly sized; the error was in the standard AVFoundation composition's crop coordinates. The composition used its downscaled render dimensions for a crop API defined in source-buffer pixels. The repaired Debug app showed the full 16:9 interview frame across the Program monitor at preview size. The source footage and saved project were not changed. Eight cutaway tracks remained unavailable during this check, so the image verifies the base interview layer only.

The regression test exercises the same boundary at small scale: it renders a 64×36 source into a 32×18 composition and checks that a bottom-right pixel survives. `downscaledPreviewKeepsTheEntireSourceFrameVisible` passed. See `Sources/FramewiseCore/MediaServices.swift` and `Tests/FramewiseCoreTests/TimelineTests.swift`.

The same live pass opened the disposable version-2 review project in the rebuilt app. It loaded as schema 3, and the first active caption appeared as white text without a black plate. Clicking the rendered caption selected its CC timeline segment and sought the playhead to 00:00.800. The temporary track visibility change was discarded before closing the isolated app; no saved project or source footage was modified.

## 2 December 2026 — Framewise timeline screenshot audit and Resolve reference gap

The screenshot supplied with the timeline complaint is Framewise's own interface, not Resolve. It shows a full-width command strip, a left track rail, 50-second ruler labels, six video/title/audio/caption lanes, video filmstrips, an audio waveform, lane colors and a bottom status strip. Those details describe the Framewise screenshot only. Earlier text that attributed these proportions and controls to Resolve was incorrect.

The fresh Framewise build was launched from `build/DerivedDataWorkspaceV3/Build/Products/Debug/Framewise.app` with the unique identifier `com.framewise.editor.resolveclose`, then opened on the populated disposable `build/FramewiseWorkrooLayoutReview.frameproj`. This avoided the older Framewise test builds that had been selected by the generic app name. In normal Edit mode, the Framewise timeline still occupied only the lower third of the screen, so the requested timeline-first composition was not met.

Added **Maximize timeline** to the actual timeline toolbar. It switches Edit to a timeline-only view while retaining the bottom Framewise workspace dock; **Restore timeline layout** returns to the regular Edit composition. `⇧⌘F` is the toggle shortcut. Expanded mode uses a 158-point track rail (9.4% on the 1680-point capture), 72–96-point lane sizing, a 36-point ruler, real filmstrips, the existing waveform, titles, captions and the same working trim/move/snap/marker actions. Both maximize and restore were exercised live. The timeline stayed editable, and no save or export occurred.

The latest Framewise capture confirms its expanded timeline layout and full-width lanes, but does not establish similarity to Resolve. The live Resolve window had no active timeline, Computer Use input returned noWindowsAvailable, and its bridge was offline. Use the official Resolve 21.1 manual figures referenced above until a read-only route opens Timeline 1. The exact-match acceptance bar is not met; do not present this pass as completed visual acceptance.

The arm64 Debug build passed with the unique bundle-ID override; `git diff --check` passed. Xcode emitted its stale CoreSimulator warning, unrelated to the macOS build. The current Framewise app is left on the expanded timeline view. All inspection used the disposable review copy; the source project, media and timeline are unchanged.

## 2 December 2026 — Direct timeline comparison

The user clarified that the supplied Resolve timeline screenshot is an exact acceptance reference, not a loose inspiration. The screenshot shows a compact left track-control rail (about 9–10% of the timeline width), one dense toolbar row, 50-second ruler intervals labeled `MM:SS.mmm`, approximately 45-point track lanes, and a dark neutral canvas. Selection is shown as a blue tool tile; editing actions use red icons. Video clips display filmstrips and clip names, audio clips show waveforms, and tracks are ordered V2/V1/T1/A1/A2/CC with visibility or mute controls at the right edge of each header.

Framewise's previous live screenshot had a wider rail, oversized expanded rows, clip-count labels absent from the reference, and frame-style ruler labels. Those differences were removed or corrected in `Sources/FramewiseApp/EditorWorkspace.swift`: rail width is 148 points, ordinary lanes are 42 points, ruler labels use the existing `formatTime` output, extra counts are removed, and tool/action colors and active selection match the supplied layout. `Sources/FramewiseApp/ResolveWorkspaceShell.swift` retains the full-width timeline and six persistent workspace buttons. The rebuilt populated Edit screen was captured after launching the exact arm64 Debug bundle.

This confirms close visual alignment for the timeline panel's proportions and command hierarchy. The surrounding Framewise workspace and bottom navigation remain Framewise-specific, so do not claim the full application is pixel-identical. No editing engine, project format, media, or Resolve project was changed. Build passed; no regression suite was run in this visual-only comparison.

## 2 December 2026 — AI Mentor conversation hierarchy

The populated Edit screenshot showed the Mentor beside the Inspector and timeline. Its separate stacked Ask/Edit and Project/Clip segmented rows, followed by another context-label row, spent substantial vertical space before the conversation began. The new layout combines mode, scope selection and model refresh in one compact toolbar row. The current project or clip evidence remains visible directly below it, so the active context is still explicit.

The empty thread now presents a welcome card whose label makes the distinction clear: Ask is advice only; Edit prepares a proposal that must be reviewed before application. Assistant responses are set in readable, bordered conversation cards, while user prompts remain right aligned. Existing suggestions, local-model settings, contextual evidence, timecode navigation, cancellation and reversible review actions are retained.

The arm64 Debug build succeeded after implementation. The pre-change screen was observed live, but Computer Use could not reconnect to the rebuilt app after the older app process was closed. Post-change visual comparison and live scope-menu interaction remain unverified; do not treat the source change or build as visual acceptance. No model request or edit was made to the Workroo review project.
## 2 December 2026 — Preferences, Project Manager and expanded timeline follow-up

The current Framewise interior pass is still active after the six-workspace shell. The user asked to continue because the rebuild had not met the full visual-overhaul bar. Resolve remains the primary reference, but this pass did not alter any Resolve project. The Resolve Workroo window reported the Edit workspace selected but did not have an active timeline open; the user's supplied timeline capture remains the direct comparison target.

Preferences now uses a persistent Projects / Editing / Local AI category rail alongside grouped settings. Live interaction verified that each category changes its actual content, the default folder chooser is available, timeline zoom/snapping and frame-rate preferences remain bound to their existing keys, and Local AI setup opens with hardware/model information without starting a download. The current model state can be absent while manual editing remains available. This is an improvement over the previous generic tab layout, though the detail forms still rely on standard macOS `Form` controls and remain a future refinement area.

Project Manager now has a compact header with Local storage status, centered Framewise title, search, sort and grid/list controls; its second row gives project count, thumbnail sizing and an actionable default-folder path. Live inspection verified switching grid/list and selecting/opening the disposable review project. The review environment contained one project, so this capture does not establish the appearance of a populated customer library. The New Project form and its cancellation path had been inspected in the preceding pass; no project was created here.

The expanded Edit timeline previously fixed track rows at 96 points and left a conspicuous empty band below the six populated lanes. `TimelinePanel` now calculates expanded row height from the available viewport after toolbar, ruler, track label and padding, bounded to 64–120 points. On the rebuilt arm64 app, all six lanes filled the expanded editing area while retaining their order, ruler cadence, filmstrips, waveform, caption lane, track controls, selection state and working toolbar. Restore returned to the normal Edit layout. The disposable review project was returned to Project Manager without saving, exporting or changing timeline content.

Arm64 Debug build passed and `git diff --check` passed. No regression suite was run for this UI-only change. Known CoreSimulator version warning remains unrelated to the macOS build. Graphify was not used. The broader overhaul is still active; do not claim a one-to-one match for the whole app, and continue with interior visual verification before Dock icon/banner work.

## 2 December 2026 — New Project setup re-layout

The previous New Project sheet presented a small generic form. The current layout in `Sources/FramewiseApp/ProjectLibraryView.swift` gives setup a 900×590 working surface: sequence, project name and save location sit in a narrow left rail; the larger right side is a starting-media pool with a visible Add Footage action and a drop target. A compact footer repeats the frame rate and states that original files remain in place. This follows Resolve's separation of project settings from incoming media while keeping Framewise's actual capabilities and existing `EditorStore.openProject` / `importMedia` path.

The rebuilt layout was visually inspected before opening the native picker. The previous generic app lookup later returned the older `com.framewise.editor.transformui2` process and its compact sheet; that screen is stale and is not evidence for the current source. The current `com.framewise.editor.resolveclose` review process stopped responding during a native file-picker interaction. Activity Monitor identified its Open and Save Panel Service; the isolated review process was closed without submitting Create Project. The review library showed one existing project afterward. No project was created and no source media was copied, moved, imported into a saved project or edited.

Picker behavior is therefore not accepted as verified: it opened, but CUA could not confirm that the selected `C0038.MP4` returned to the pending list. It is not yet clear whether the native panel, its service, or the automation bridge caused the stall. Re-test with one current arm64 bundle at a time and cancel without creating a project. The new sheet's layout and build are verified; post-selection import remains open. No regression suite was run for this SwiftUI-only change.

## 2 December 2026 — Project Manager hierarchy pass

Direct reference: the user's DaVinci Resolve Project Manager captures and the installed Resolve Project Manager observed during the hands-on tour. Resolve keeps storage destinations and application identity in the upper bar, then places the project heading and its view/search controls on a separate compact row. Framewise now applies that hierarchy: Local remains at the upper left, Framewise is centered, and project count, thumbnail scale, sort, grid/list, and search are grouped on the row below. The default project folder moved into the footer beside local-storage status so it no longer competes with browsing controls.

Implementation: `Sources/FramewiseApp/ProjectLibraryView.swift`. This keeps the actual local-only project library and its working grid/list, search, sort, thumbnail sizing, folder selection, and New Project entry. Resolve's Network and Cloud destinations are intentionally not represented because Framewise does not implement them. Arm64 Debug compilation and `git diff --check` passed. A post-change live screenshot could not be captured: Computer Use connected only to a stale registered bundle, so visual acceptance remains open and the older window was closed. No saved project, project contents, or media were changed.

## 2 December 2026 — Resolve timeline identity pass

Direct reference: the user's supplied Resolve Edit timeline capture and the installed Resolve Edit page observed during the hands-on tour. Its visual grammar is a compact tool row above the ruler, a fixed track-control rail, restrained type-colored lane identity, blue video filmstrips, green audio blocks with visible waveforms, purple titles, orange captions, a continuous red playhead, and a narrow bottom status strip showing readiness, frame rate, and current timecode.

Framewise already had the core editing interactions and geometry: selection, trim and blade tools, split/delete, undo/redo, track creation, title insertion, markers, snapping, zoom/fit, draggable clips, frame strips, waveforms, and caption/title blocks. This pass reuses those operations while making track identity easier to scan, matching title insertion to Resolve's visible “Title” action, and adding the same compact status information at the bottom. The changes are in `Sources/FramewiseApp/EditorWorkspace.swift`; selection, clip moves, trims, rendering, serialization, and undo/recovery behavior are unchanged.

Verification: arm64 Debug build and `git diff --check` pass. The screenshot-level check is still open because Computer Use has only attached to stale registered app builds; do not claim that the current timeline is visually accepted until the current bundle is captured. No user project was opened, edited, saved, or exported in this pass.
