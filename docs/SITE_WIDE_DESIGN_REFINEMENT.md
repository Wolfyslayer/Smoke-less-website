# Site-wide visual refinement

Owner requests the new compact Smoke Less profile/settings design language across wolfyslayer.online while retaining each project's existing colors. Refine rather than replace existing branding and functionality. This is a proposed implementation plan, not completed UI.

## Source audit
Hub.tsx/hub.css use scoped hub tokens and project card accents, with layered CSS overrides. SiteNavigation.tsx serves hub and Smoke Less and account contexts; Vape Calculator has its own Navigation.jsx and language dialog; ShadowSlayers public/shadow-slayers/index.html is standalone HTML with inline CSS and separate navigation. The build also bundles the ShadowSlayers dashboard. Inventory all routes and current computed palettes before edits. Do not assume one React component can run in every build target.

## Design requirements
Keep current hub black/silver/blue, Smoke Less green/teal, Vape Calculator orange and ShadowSlayers purple, using actual existing theme values rather than sample colors. Preserve transparent project logos, typography identity, artwork and project-specific navigation. Shared semantic CSS tokens for surfaces, text, borders, accent, focus, danger, spacing, radii and control sizes; scope by project and theme. Share CSS primitives across React and standalone pages where build permits; avoid global style leakage. Compact grouped rows with icons, consistent cards, buttons, forms, dialogs, tables, empty/loading/error states, responsive grids and clear heading hierarchy. Preserve marketing hero layouts where appropriate; do not turn every landing page into an app settings screen. Maintain existing light/dark modes; audit unsupported theme contexts before adding them. Swedish/English, existing default language per project, mobile-first, keyboard focus, contrast, reduced motion and accessible dialogs.

## Scope and acceptance (0/10)
- [ ] Inventory all routes, existing palettes and before screenshots.
- [ ] Shared scoped design tokens and primitives.
- [ ] Hub project cards, hero, navigation and footer.
- [ ] Smoke Less landing, download, beta, support, privacy, changelog and account.
- [ ] Vape Calculator overview, calculators, DIY, recipes, guide and account; preserve formulas and storage.
- [ ] ShadowSlayers landing, legal pages and dashboard integration; coordinate dashboard source repo separately if necessary, never edit generated bundles as source.
- [ ] Shared auth, verification/recovery, account and language dialogs; preserve per-project return routes and Discord dashboard login distinction.
- [ ] Existing website admin UI, keep available until explicit parity acceptance; preserve release lock and private beta access.
- [ ] Responsive visual QA across project colors, supported themes, languages, mobile/desktop, keyboard and zoom; before/after screenshots.
- [ ] npm run verify and required CI; verify built route paths, assets, metadata and links. No production deployment until owner approval under existing workflow.

Do not change authentication, RLS, calculator logic, release workflows, API contracts, private APK/OTA distribution or SEO URLs solely for styling. No new paid service. Coordinate backend work with consumer/admin app PRs; keep this design PR isolated. Update checklist with evidence, CI and remaining manual tests. Start implementation only after owner approves scope or asks to proceed.

## Implementation checkpoint
- Shared geometry, hub/navigation, Smoke Less, account, Vape Calculator, ShadowSlayers landing and beta/admin CSS implemented through 022b5efb8c7953f5c5c03cf4428a62382c88fc69.
- Build workflow passed: https://github.com/Wolfyslayer/Smoke-less-website/actions/runs/46864738191. PR #57 mergeable and draft at inspection.
- Seven of eight broad work areas have initial styling changes; this is not acceptance of the ten scope criteria above.
- Dashboard is bundled separately; public/shadow-slayers/dashboard/index.html is not a tracked source at this branch. Coordinate changes in Wolfyslayer/ShadowSlayers-Bot, not generated output. Legal pages and all route-level visual checks remain unverified.
- Before/after screenshots, actual browser rendering, keyboard/zoom, both supported themes and locales, authenticated beta/admin states remain pending. No production deployment or backend changes performed by this design work.
- Visual acceptance matrix: check hub, Smoke Less home/download/support/privacy/changelog, beta/admin/account, recovery/confirmation, Vape overview/calculators/DIY/recipes/guide/account, ShadowSlayers landing/legal/dashboard at 360, 390, 768 and 1440 CSS px; check navigation, wrapping, focus, contrast, overflow, reduced motion and unchanged functional behavior. Use authorized test accounts only; no production writes for visual QA.
