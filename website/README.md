# ShelterBar website

Static official website for ShelterBar. The public assets are in `dist/`.

```sh
python3 -m http.server 4178 --directory dist
```

The download links target the tagged v0.5.19 GitHub release (build 45).
Update all matching links and version text together for a new release.
The home page reads public GitHub Releases to count published DMG and ZIP
assets across all versions. The dated count in `dist/index.html` is the
fallback when the API is unavailable. Refresh that snapshot when publishing.
The Xiaohongshu feature uses the original video and a dated interaction snapshot.
The autoplay shelf is a labeled illustration, not a native app screenshot.
It opens an empty shelf and drags three menu-bar glyphs into it in a loop.
The animation pauses offscreen, supports a pause control, and shows its final
state when reduced motion is requested.

The official site at `shelterbar.zhengjian.me` serves its static files from
`/opt/shelterbar/current`. Apply changes to the relevant files so the existing
`/privacy/` page remains available. The site uses no external web fonts,
analytics, third-party scripts, or account sign-in.

`dist/privacy/index.html` is the Chinese and English privacy policy. The live
sites still serve the marketing homepage for `/privacy` until this file is
deployed and the host serves it instead of falling back to `index.html`. Do not
deploy from this repository snapshot; the maintainer publishes the site.
