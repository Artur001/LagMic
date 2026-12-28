# Preview renderer

Pictures of holes and props without Roblox Studio. Setup once: `cd tools/render && npm install`.

```
node tools/render/hole.mjs clover_1                                   the tee view, sculpted version if its art files exist
node tools/render/hole.mjs clover_1 --version parts --all-views       every view on one sheet, plain Roblox parts
node tools/render/hole.mjs clover_1 --view "top;orbit:40,25,90" --size 960x540 --time 1.5
node tools/render/hole.mjs oak_a --all-views                          a single prop in the studio
node tools/render/sheet.mjs "oak_*" windmill_tower --out sheet.png    props, both versions side by side
node tools/render/sheet.mjs --file core                               every prop of one art file
```

Files are read from `assets/`; `--assets <folder>` reads another folder with the same layout. `--help` lists all options.
Pictures go to `build/render/` unless `--out` says otherwise.
