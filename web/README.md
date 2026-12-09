# Gloamux website

[English](README.md) · [繁體中文](README.zh-TW.md)

Static product site for [gloamux.gloamkit.net](https://gloamux.gloamkit.net/), with English at `/` and Traditional Chinese at `/zh-tw/`. Product downloads are hosted on GitHub Releases.

## Sources and generation

- `scripts/build-site.py` generates both language pages, `sitemap.xml` and `llms.txt` from `PAGES`. Edit that source instead of generated HTML.
- `scripts/head.js` is embedded before CSS into both pages for theme restoration and saved-language routing. Keep this bootstrap synchronous; do not add a network dependency to first paint.
- `public/site.js` handles theme controls, navigation, tour tabs and the terminal demonstration. `public/motion.js` adds the dusk field, palettes and interactive terminal.
- `public/style.css` provides responsive layout, light/dark appearance and reduced motion. `public/` is the deployable static root; development tools are not shipped there.

From `web/`:

```sh
python3 scripts/build-site.py
python3 -m http.server 8311 --bind 127.0.0.1 --directory public
```

Preview `/` and `/zh-tw/`. Check theme/language selection, keyboard navigation, tour panels, terminal input, narrow layouts and reduced motion.

## JavaScript style

Use the [Airbnb JavaScript Style Guide](https://github.com/airbnb/javascript) with project-specific exceptions in `eslint.config.mjs`: classic browser scripts/IIFEs, hoisted function declarations, DOM parameter property updates and render loops are intentional. No React, bundler or browser runtime package is required.

The pinned development-only ESLint/Prettier versions and dependency lockfile make the checks reproducible. The explicit rules are Airbnb-derived; they do not claim to enforce every upstream guideline or use the incompatible legacy airbnb-base preset.

```sh
npm ci --ignore-scripts
npm run format
npm run lint
python3 scripts/build-site.py
```

Regenerate after changing head.js or public script assets so inline source and cache references match. Confirm that a second generation/format pass produces no changes. Keep behavior changes distinguishable from formatting.

## Metadata and content

Keep canonical URLs, reciprocal language alternates, metadata, social previews, JSON-LD and visible FAQ content consistent. `x-default` points to English. App facts, supported platforms, current licensing and pricing claims must match the root READMEs and product docs. “Currently free to try” does not promise permanent free updates or an open-source license.

Downloads use GitHub's stable latest-release links; the site intentionally avoids displaying a current app version. Metadata files do not prove Search Console verification, indexing, ranking or AI citations.

## Version control and hosting

Website sources and public assets are eligible for Git tracking. `node_modules`, caches, local deployment/operator scripts and hosting/account records remain excluded by `.gitignore`. Machine-specific deployment notes and the retired AWS experiment are local operational material, not portable website source.

Serve the contents of `public/` through the chosen static HTTPS host. Production hosting currently uses Nginx and Cloudflare Tunnel; local generation does not deploy. Deploy only when requested and verify the actual served pages/assets afterward.
