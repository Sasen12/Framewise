# Framewise landing page

## Goal and status

Build the public Framewise product introduction in this folder. The page is live at <https://framewise-beta.netlify.app/> on the new `framewise-beta` Netlify project under the connected Free team. It is not connected to signup or analytics. The page links to the published v1 Beta 1 DMG; it clearly warns that the app is unsigned and not notarized, so macOS may warn or block launch. The native editor work in the repository remains separate from the page content.

## Run locally

From the repository root:

```sh
python3 -m http.server 4173 --directory landing-page
```

Then open <http://localhost:4173>. Stop the local preview with Control-C.

The site uses static HTML, CSS, JavaScript, and SVG. It has no install step, external fonts, or external JavaScript packages.

## What's here

- `index.html` — page structure, metadata, interactive reconstruction, feature overview, workflow, and FAQ.
- `styles.css` — responsive visual system, editor reconstruction, and reduced-motion treatment.
- `script.js` — accessible nav menu and the fixed select → Edit → request → review → Apply → Undo walkthrough. The demo is explicitly an illustration: it does not contact a model or alter a project.
- `assets/framewise-mentor-demo.mp4` — silent 30-second H.264 walkthrough made from real app screenshots.
- `assets/framewise-mentor-demo-poster.jpg` and `assets/framewise-mentor-demo.vtt` — poster and English captions.
- `social-card.svg` — original preview treatment built around the Framewise wordmark and workspace illustration. No private or customer footage is used.
- `assets/framewise-mark.svg` — the same original edit-frame mark used by the macOS app icon. Editable source: `../Brand/FramewiseMark.svg`.

## Product claims used

Current product behavior was checked against the root `README.md`, `Sources/FramewiseCore/CreativePlanning.swift`, `Sources/FramewiseApp/InspectorPanel.swift`, `Sources/FramewiseApp/EditorStore.swift`, and `Tests/FramewiseCoreTests/CreativePlanningTests.swift` on 5 December 2026.

- Framewise is a native macOS video editor with a multi-track timeline, clip splitting/trimming, markers, editable captions/titles, and QuickTime export with companion SRT.
- Mentor can provide focused clip guidance or prepare reviewable timeline edits. A targeted selected-clip gain request is constrained to a single requested action, clip, and value; applied plans are undoable.
- The interactive reconstruction uses the verified request “Set the selected clip audio gain to −3 dB.” Its response is fixed illustrative state, not a live model demo.
- Local AI setup is optional. Manual editing remains available when setup is skipped or a compatible model is unavailable.

The page does not promise autonomous finished edits, whole-timeline visual/audio review, performance figures, pricing, launch dates, customer endorsements, broad privacy guarantees, or guaranteed round-tripping through other editors.

## Real app screenshot walkthrough
The page includes a silent 30-second H.264 walkthrough, assembled from five actual Framewise window captures. In the disposable Motion Study project, the installed local model proposed setting the selected audio clip from 0 to −3 dB; Apply set −3.0 dB, and one Undo restored 0 dB. The shots use original synthetic footage. The MP4, poster and optional English caption track live under `assets/`. This is a screenshot walkthrough, not continuous screen recording; the separately labelled interactive illustration remains on the page.

## Local review

Checked on 5 December 2026:

- Reviewed at 1440 × 1000 desktop and 390 × 844 phone widths. The layout stacks on the phone, the video fits its container, and the document has no horizontal overflow.
- The illustrated editor and timeline labels now render at 12 px, with 8 px insets in the toolbar and track surfaces; both widths were reviewed again after the change.
- All in-page links resolve. “See how it works” opens `#walkthrough`.
- Used the keyboard to select the demo clip, switch to Edit, request the example, review the proposal, Apply it, and Undo back to 0.0 dB. The real app capture separately shows the tested local-model proposal, −3.0 dB Inspector value, and Undo result.
- `ffprobe` reports H.264, 1920 × 1080, 24 fps, 30.000 seconds, and no audio stream. The start, proposal, and Undo frames were inspected; they show only the disposable synthetic project. The VTT contains five English cues covering the full 30 seconds.
- The browser smoke check confirmed video playback and its caption track at phone width. The local page check reported no console errors.

## Published URL configuration

The verified live page is <https://framewise-beta.netlify.app/>. The download CTA points directly to the Beta 1 GitHub release asset at <https://github.com/Sasen12/Framewise/releases/download/v1.0.0-beta.1/Framewise-v1.0.0-beta.1-UNSIGNED-UNNOTARIZED.dmg>. The page warns that the app is unsigned and not notarized and may be warned about or blocked by macOS. “See how it works” points to `#walkthrough`; no waitlist or analytics provider is wired in.

The Open Graph and Twitter image paths and `og:url` are absolute for the verified live host. The favicon uses the new edit-frame mark. The page, icon, social card, and 30-second demo were verified at the Netlify URL after deployment.

## Design references

References informed the editorial hierarchy, product-UI proof, short ordered workflow, and scannable feature sections. The page uses original copy and CSS/SVG interface art; it does not reuse reference-site layouts, logos, screenshots, testimonials, or assets.

- <https://www.heyeddie.ai/>
- <https://www.usevyra.com/>
- <https://invideo.io/make/ai-video-editor/>

## Next steps

1. Keep the beta download URL aligned with the current GitHub release asset; do not imply signing/notarization or a successful Gatekeeper launch until verified.
2. Set a custom canonical domain only if one is selected; the current canonical URL and social-image URLs point to the verified Netlify host.
3. Review copy, metadata, and media when product behavior changes; retain the unsigned/notarization disclosure until a trusted installer is available.
