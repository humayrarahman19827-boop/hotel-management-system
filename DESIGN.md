# Hello Again landing page design

This guide describes the public homepage at [helloagain.ae](https://helloagain.ae/). The page introduces the relationship app and its magnetic recorder, shows how a conversation becomes a follow-up, and helps visitors compare plans. The signed-in workspace lives at `/app/`.

## Visual direction

The opening feels like a product launch: light, tightly set type and three physical recorders over a near-black field. The background warms from burgundy to a pale neutral behind the workspace preview. The recorder story moves through cream, white, and a dark photograph. A white product showcase leads into dark pricing, a white FAQ, and a near-black footer.

Use red to draw attention to a primary action, a selected state, or the recorder's status light. Let the hardware finishes, app imagery, and sample portraits supply the remaining color. Keep the copy short and concrete. Describe what someone can do with a conversation, a contact, or a commitment.

## Foundations

| Role | Value | Where it appears |
| --- | --- | --- |
| Brand | `#FD272F` | Primary actions, pricing highlight, recorder accents |
| Ink | `#202126` | Headings and primary text on light surfaces |
| Muted | `#67656B` | Supporting text on light surfaces |
| Coral | `#B52030` | Secondary red accents |
| Line | `#DEDCDD` | Dividers and subtle borders |
| Paper | `#F7F6F5` | Warm neutral token |
| Dark | `#131215` | Dark surface token |
| Green | `#28735C` | Positive semantic accent |
| Attachment surface | `#F3EFEA` | Warm backdrop for the phone and recorder |
| Workspace surface | `#F8F8F9` | Dashboard canvas with white panels |
| Pricing surface | `#0F0E11` | Near-black field with a low red glow |
| Footer surface | `#121214` | Footer background |

The intro gradient runs from `#100F12` through `#171115`, `#36171F`, `#57232C`, and `#B69192` to `#F3EFEA`. A subtle signal pattern sits behind the hero. Keep both below the content so they stay decorative.

- **Typeface.** Use the bundled variable Inter. Body defaults to 16 px at 1.55 line height. Display headlines use weight 345, line height 1.045, and tracking of -0.062em. Use heavier weights for control labels, stats, and prices.
- **Scale.** The desktop hero heading uses `clamp(50px, 5.3vw, 79px)`. Main section headings use `clamp(39px, 4.6vw, 68px)`. The mobile hero uses `clamp(40px, 9.7vw, 64px)` and main section headings are 34 px at 390 px wide. Hero supporting copy uses 16–20 px on desktop and 15 px on mobile.
- **Grid and spacing.** The shared `.shell` caps content at 1192 px. It subtracts 112 px from the viewport at desktop sizes, 64 px at 950 px and below, and 36 px at 700 px and below. The flow and pricing sections use 74–118 px desktop vertical padding. Keep the dashboard compact relative to the display typography.
- **Shape and depth.** Use 7 px corners for hero buttons, 20 px for the outer desktop dashboard frame, 13 px for its dashboard surface, 24 px for pricing cards, and pill shapes for the billing control. Use thin borders and reserve stronger shadows for the dashboard frame, device imagery, and the featured plan.
- **Brand and icons.** Use the supplied Hello Again wordmark. It appears white in the header and footer. Use the inline Hugeicons sprite for interface symbols and the existing plan illustrations for the three pricing cards. Pair important icons and swatches with labels.

## Page anatomy

| Section | Composition and behavior |
| --- | --- |
| Header | White wordmark at the left, `The app`, `Recorder`, `Pricing`, and `FAQ` anchors in the center, and an outlined `Open the app` link at the right. At 700 px and below, the menu button opens a dark panel with the same links. |
| Hero · `#introduction` | `A better memory for the people you meet` and a short explanation on the left. Red `Open Hello Again` links to `/app/` and outlined `Meet the recorder` jumps to `#device`. The right side shows only the three recorder finishes. Black sits low at the left, sage is in the middle, and off-white sits highest at the right. Match their lean, camera angle, and wordmark placement. Use a red raised wordmark on off-white and black, and a deep-green wordmark on sage. |
| Workspace preview · `#dashboard` | Tall, light sample workspace with a slim sidebar, real photo avatars, and a translucent outer frame that fades into the next section. `Today` is the default view, with stats, follow-ups, meetings, and upcoming items. `People` shows the contact list. `Pipeline` groups relationships under Active, Keep warm, Partners, and New. Only the three view buttons change the preview. Keep the sample and authenticated workspace separate. |
| Magnetic attach · `#attach` | A warm cream surface, short copy on the left, and an orange iPhone with a black recorder on the right. The recorder moves into the magnetic area below the camera plateau. Keep the lenses clear and the recorder aligned inside the back panel. |
| Notification · `#notify` | On white, the phone turns from back to front and wakes to the `Recorder attached` notification. The phone arrives from the previous scene when WebGL is available. Text sits to the right on desktop and above the phone on narrow layouts. |
| Side button · `#recording` | A full-bleed close-up shows a hand pressing the off-white recorder's side button with its red light on. A dark gradient behind left-aligned white text preserves legibility. On mobile the photo sits beneath the copy and fades into the dark section. |
| App showcase · `#flow` | `A conversation in, a plan out` sits centered on white above three device screens for Today, People, and Pipeline. Keep the responsive composite image, its soft shadow, and the red `Try Hello Again` link. This section explains the outcome of recording. |
| Pricing · `#pricing` | Dark field with three cards and a Monthly/Annual toggle, defaulting to Monthly. Plus has a red-to-dark gradient, `Most popular` badge, and white CTA. Standard uses a red CTA. The recorder card shows one product render at a time with labeled Off-white, Sage, and Black swatches. |
| FAQ · `#faq` | Centered heading and five native disclosure rows on white, in a column up to 760 px wide. Cover app use without hardware, magnetic compatibility, recording consent, Google data, and deletion. The plus icon rotates when a row opens. |
| Footer | Large white logo, Product and Information link groups, a red app CTA, and a fine divider above copyright and partner credits. Keep Privacy Policy and Terms of Service easy to find. |

## Pricing and product copy

| Offer | Monthly | Annual | Page positioning |
| --- | --- | --- | --- |
| Standard | $10/month | $7/month, billed $84 annually | Contacts, notes, business-card scanning, a digital card, follow-ups, transcripts, and Ask Hello Again. |
| Plus | $20/month | $17/month, billed $204 annually | Standard plus higher allowances, recorder summaries and action plans, pipeline follow-up settings, contact export, and priority support. |
| Recorder | $129 one time | Same one-time price | Optional hardware marked `Coming soon`. Its price stays visible when billing changes. |

These are the offers shown on the landing page. The scan, transcript, and assistant allowances in the source are placeholder copy per the redesign notes. Confirm them before reusing them as sales terms. Preserve the distinction between the app and upcoming hardware, and confirm the copy about notification-triggered recording and Google Calendar against the product before changing or republishing those claims.

## Responsive and motion behavior

- **Wide layouts.** Use the split hero, the two-column workspace preview, and three equal pricing cards with 16 px gaps. The attach and notification scenes alternate which side holds the image.
- **At 1080 px and below.** Standard and Plus become two columns, with the device card spanning both. At 950 px and below the workspace sidebar narrows and dashboard stats and pipeline columns reflow.
- **At 700 px and below.** Stack hero copy and product art, turn the workspace sidebar into a top bar, and stack the story and pricing cards. Keep the footer links in two groups with a full-width app action below. Check wraps around 390 px and at a 320 px viewport.
- **Intro.** The header, headline, paragraph, actions, and workspace preview enter from above in a stagger. The text uses a 0.8-second animation of opacity and position. The pre-rendered hero poster occupies the same frame as the Three.js scene, which fades in once ready.
- **Scroll story.** Lenis smooths wheel scrolling. Scroll progress controls the recorder's approach, the phone's turn and handoff into the notification, and a subtle scale on the button photograph. Keep the story readable when scrolling quickly, reversing direction, or jumping to an anchor.
- **Fallbacks.** Honor `prefers-reduced-motion`. Keep the hero poster, assembled phone render, drawn notification phone, and button photo available. Use the supplied WebP layers if the Three.js scene is unavailable. The first workspace view and both rates are readable without JavaScript.
- **States and access.** Preserve visible keyboard focus, the skip link, the menu's Escape behavior, selected states for view and swatch buttons, and the billing toggle's announced price changes. Keep informative image descriptions and native FAQ controls.

## Implementation references

| Source | What it controls |
| --- | --- |
| [index.html](frontend/web/about/index.html) | Section order, copy, icon sprite, sample workspace, prices, and navigation |
| [landing.css](frontend/web/about/landing.css) | Landing-specific tokens, breakpoints, layouts, and animation styles |
| [landing.js](frontend/web/about/landing.js) | Menu, workspace views, billing, swatches, and scroll motion |
| [hero-scene.js](frontend/web/about/hero-scene.js) | Hero render, finish materials, positioning, and lighting |
| [hardware-scene.js](frontend/web/about/hardware-scene.js) and [phone-screen.js](frontend/web/about/phone-screen.js) | Magnetic placement, phone turn, and screen animation |
| [media/](frontend/web/about/media/) | Recorder models and renders, hero poster, recording photo, phone composite, and sample portraits |
| [Landing-page setup](docs/landing-page.md) and [browser checks](frontend/test/landing/test_landing.py) | Preview, build, deployment, and regression checks |

Use the current landing source for design details. The original design-system section in the older setup notes describes a previous version of the homepage.
