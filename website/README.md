# Tina website

The [public site](https://zbl-jerry.github.io/tina/) uses static Astro pages and one interactive React desktop. Product data comes from a tagged Tina release. The native app does not depend on Node.

## Run and verify

Use Node 24 in this directory. The checked-in snapshots support offline page builds. Without a verified download file, buttons lead to the GitHub Releases list.

```sh
npm ci
npm run dev
```

The default URL ends in `/tina/`. To check the same build that Pages serves, run these commands from this directory.

```sh
npm run check
npm test
npm run release
npm run build
npx playwright install chromium
npm run e2e
```

With local Chrome installed, `BROWSER_CHANNEL=chrome npm run e2e` also works. To test the release-list fallback, run `npm run release -- --releases-only` before building. For a domain root set `SITE_BASE=/` and `SITE_ORIGIN` to the site's HTTPS origin for the build.

## Fix the website or the guide

Open a PR against `dev`. Edit the articles under [src/content/guide](src/content/guide), retaining the same article and step IDs across languages. Both the shareable page and the desktop guide read these files. A step link such as [the bilingual captions tutorial](https://zbl-jerry.github.io/tina/guide/live-captions/#bilingual) should open the matching scene and step when the visitor starts the demo. Recheck the menu, download and narrow layouts. Keep the product snapshots unchanged for site-only fixes.

## Update after a Tina release

[Website release sync](../.github/workflows/website-sync.yml) checks stable releases on publication, daily and on manual request. Its macOS job generates a candidate bundle keyed by the tag and full commit. Download the bundle and review REVIEW.md. A change that only affects performance still needs a review decision.

To regenerate a candidate on an Apple Silicon Mac with Xcode and authenticated GitHub CLI, run the following from the repository root after fetching the release tag.

```sh
tag=v3.20.1
candidate=$(mktemp -d)
website/scripts/export.sh "$tag" "$candidate"
node website/scripts/sync.mjs "$candidate" "$tag" "$(git rev-parse "refs/tags/$tag^{commit}")"
cat "$candidate/REVIEW.md"
```

Review catalog, permissions, notes and release JSON together. Copy the four approved files to website/data. Record the affected feature IDs, reviewed articles and scenes, decision and reason in data/changes/VERSION.json using [the existing record](data/changes/3.20.1.json) as a template. Update translated steps, OS limits, signing notices, permission conditions and tests when relevant. Preserve old shared URLs when renaming articles. Run the verification above. Merge the reviewed update into dev only after CI passes. The workflow publishes the committed snapshot as a unit.

## Recovery

Run the **Tina website** workflow on dev with **releases_only** selected to remove direct download buttons when an asset is withdrawn. For a site regression revert the affected site commit through a dev PR, retaining a verified product snapshot. Check the Actions summary, public home, desktop, tutorial deep link and download destination after deployment. Do not roll back the native application. If a tag has moved, investigate it before restoring direct downloads.
