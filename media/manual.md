# Pixel Studio · 0.13.1

Draw and animate pixel art inside Godot using the editor's native theme, fonts, controls, and icons. Export individual PNGs, PNG sprite sheets, animated GIFs, or native AnimatedSprite2D scenes.

## Install or try

To try the included project, import `project.godot` into Godot and click **Pixel Studio** beside 2D / 3D / Script.

To install in your game, copy `addons/pixel_studio` into your project's `addons` folder. Enable **Pixel Studio** in **Project → Project Settings → Plugins**. Keep your game's existing `project.godot`.

To update, export any artwork first, disable the addon, close Godot, replace `addons/pixel_studio`, reopen Godot, and enable the addon again. Exported PNGs and saved Godot scenes are independent of the addon folder.

Verified on Windows in Godot 4.7.1, with core and demo-readiness checks also passing on 4.7. Other platforms and versions have not been tested. No external packages or network access are required.

## Second audit and PNG recovery in 0.11.1

- Project-local PNG recovery saves unexported work after 1.5 seconds of idle time and flushes on native editor save/close and addon shutdown. Restore is explicit; a new session is never silently replaced.
- Animation name, FPS, Loop, and Autoplay participate in document history and unsaved-state tracking. Undo can return to the saved revision. Name typing merges into one action without repeatedly copying every frame.
- New/Import history restores document identity as well as pixels. Save As retains the chosen filename through pixel undo/redo.
- Scaled sharing PNGs keep the original-resolution document marked unexported. Use a full 1× PNG sheet or native scene export to clear that indicator.
- Native scene exports retain existing resource UIDs and remap new UIDs to the final file. Export writers use unique temporary names, preserving unrelated sibling files.
- Losing window focus ends a paint stroke and cancels move previews. Mouse gestures belong to the initiating button and finish at release coordinates, including releases outside the canvas.
- Large palette dialogs scroll and refit to small/high-scale windows. Long palette names stay clipped with tooltips. Tool hotkeys return focus to the canvas so arrow nudges work after palette use.
- PNG import checks dimensions and file size before decoding. Pending SpinBox text is committed when confirming relevant actions.

### Recovery workflow

Recovery uses ordinary PNG frames and a checksummed settings manifest under `res://.godot/pixel_studio/recovery`. Frame order, dimensions, selected frame, FPS, animation name, Loop/Autoplay, and source identity are retained. Two complete generations protect the previous valid save against interrupted writes; corrupt newest copies fall back to an earlier valid generation.

On reopening Pixel Studio, choose **Recover**, **Discard Recovery** (with confirmation), or **Cancel**. Cancel returns to 2D and keeps the prior copy for later. Editing a fresh session starts only after that prior copy is resolved. **Sprite → Recover Session** can also review the current session's most recent checkpoint; restoring over current edits asks first, and canceling that request leaves autosave active.

Recovery waits for gestures to finish. Native editor save/close and addon shutdown flush completed artwork. A full 1× PNG or Godot scene export clears recovery; a scaled PNG, single-frame export from a multi-frame document, or GIF does not. Recovery is a local safety copy, not a portable artwork format: clearing `.godot`, disk/write failures, and changes made since the last completed checkpoint can still affect recovery. Keep using Export for permanent files, and export before updating from an older addon version that did not have recovery.

## Performance and native-editor polish

- Frame thumbnails are bounded to 64 pixels, while full-resolution preview textures are created on demand and reused. Canvas and preview share their frame texture. Unchanged neighboring onion guides are cached.
- Palette color picking updates the existing controls, retaining keyboard focus and scroll position. Structural palette edits rebuild only when needed.
- Selection drags reuse a preview image and restore only the previous patch area between positions. Source pixels and undo behavior remain exact.
- A scanline fill replaces per-pixel Image calls. A 512 × 512 fill benchmark on this machine measured approximately 3.2× faster than the previous implementation, with identical output.
- Empty eraser/fill actions preserve redo and do not add undo entries. Frame and history buttons disable when their actions are unavailable.
- Preview playback retains fractional timing, catches up after a slow frame, respects Loop, and stops work while hidden. Play restarts completed non-looping animations.
- Brush controls wrap together in smaller windows; inspector tabs scroll, and native editor layout stores the split positions and selected inspector tab. The inherited Godot font, theme, and icons remain in use.
- PNG, native scene, GIF, and palette file replacements preserve existing files until a complete output is available. A backup is retained if replacement fails. Exports outside the project no longer trigger a project filesystem scan.

The addon-only ZIP contains just `addons/pixel_studio`, including its license and instructions, for installing into an existing game. The full ZIP also contains the example project and tests. Both install the same addon code.

## Project palettes

The **Palette** tab displays Full Sail Labs at the top, with every custom palette stacked underneath in a scrolling list. Click a palette's heading or use the selector to choose which palette to manage. Use **Manage → New Palette** to start empty, or **Duplicate Palette** to make an editable copy of Labs or another palette. Give it a unique name, then use **Add Left Color** or **Add Right Color** to save the corresponding drawing color.

Left-click a swatch to set the left-button ink; right-click to set the right-button ink. **Edit Color** and **Remove Color** change the selected swatch. Editing also updates whichever drawing button you used to select it. Alpha is preserved. Selection, focus, and hover outlines sit outside the color area so highlighting never tints the swatch. Keyboard Enter/Space selects left ink; Shift selects right ink. Manage also lets you rename or delete custom palettes; deleting asks for confirmation. Labs remains available and cannot be changed or deleted.

Changes save automatically to `pixel_studio_palettes.cfg` in your Godot project's root. Each project has its own named palettes (up to 128, each with up to 256 colors). Reopening the editor starts on Labs; use the selector to return to a custom palette. Keep this file with your project, including in version control if sharing palettes. Replacing the addon folder leaves palettes intact. To reuse palettes in a different project, copy this file into that project's root before opening Pixel Studio; copying replaces that project's palette collection.

Failed saves keep the previous palette and show an error. A malformed palette file is preserved and editing is blocked until the file is repaired or moved aside. No palette file is created until you make a custom palette.

## Smart Palette Builder

Open **Palette → Smart Palette Builder**. It starts from your current left-button color. Choose a base color, give the palette a unique name, and preview the labeled colors before clicking **Create Palette**.

- **Shading + Complementary Accents** creates five shading colors (deep shadow, shadow, exact base/midtone, light, highlight) plus an opposite-hue accent with its own shadow and light.
- **Shading Ramp Only** creates the five shading colors. Small hue shifts accompany the changes in brightness and saturation.
- The source menu includes original retro-inspired **Handheld Greens (4 colors)**, **Pocket Grays (4 colors)**, **Micro Brights (4 colors)**, and **Arcade Mix (16 colors)** presets, encouraging work within a limited color count.

Neutral bases use a gentle blue accent. Black or white bases can produce repeated shading colors because there is less room to darken or lighten them; a midtone base gives a wider range. Builder colors are opaque. You can edit their alpha afterward using the usual palette controls.

Creating a palette saves an editable copy under Labs in the project palette file. Previewing or canceling changes neither your artwork nor your drawing ink. Presets and the Labs palette remain intact when you edit a saved copy. This is a deterministic color helper with no network service or automatic drawing.

## Cursor zoom and quieter checkerboard

The **mouse wheel zooms into the artwork pixel under the cursor**, allowing you to reach different parts of the image without drag-panning. The view is bounded so cursor zoom cannot push the image away from the workspace. Toolbar zoom buttons use the view center.

**Drag-panning remains disabled.** Zoom-out stops at Fit and recenters the complete image; it cannot shrink artwork into a tiny image. The blue outline and inner clipping window remain removed.

The checkerboard now uses two close shades derived from the active editor theme, with roughly 2% luminance contrast. Its screen size and alignment stay fixed while zooming. The quieter pattern is used in both the canvas and animation preview.

The dark surround remains outside the artwork bounds. With Grid enabled, a plain backing replaces the checkerboard inside the artwork bounds so two repeating patterns do not clash. The grid uses uniform single-screen-pixel lines at 600% zoom and above.

## Drawing

- Pencil, eraser, contiguous fill, and color picker.
- Rectangle and freehand lasso selections with pixel-aligned cut-and-move previews.
- Brush sizes from 1–32 pixels, with square or round tips and an exact cursor footprint.
- Optional pixel-perfect corner cleanup for the 1-pixel pencil.
- Primary/secondary colors with alpha, color swapping, the Full Sail Labs palette, and saved project palettes.
- Horizontal mirrored strokes, pixel grid, and adjacent-frame onion skin.
- Native undo/redo buttons and artwork keyboard shortcuts.

| Input | Action |
| --- | --- |
| B / E / F / I | Pencil / eraser / fill / picker |
| M / L | Rectangle selection / freehand lasso |
| Arrow keys / Shift+arrows | Nudge selection 1 / 10 pixels |
| Esc / Ctrl+D / right-click | Deselect or cancel a selection move |
| Alt-click | Pick primary color |
| X | Swap colors |
| [ / ] | Decrease / increase brush size |
| Left / right mouse | Primary ink / secondary ink or eraser |
| Mouse wheel | Zoom into the artwork pixel under the cursor |
| Ctrl+Z | Undo artwork |
| Ctrl+Shift+Z or Ctrl+Y | Redo artwork |
| Ctrl+S | Open image / animation export |

Brush size applies to pencil and eraser. Fill and picker do not use a brush footprint. Focused native text fields retain their own text undo/redo. Clicking the canvas returns keyboard focus to artwork editing. Other Godot workspaces keep their normal scene shortcuts.

Enable **Pixel Perfect (1 px)** beside Brush Size for cleaner stair-step strokes. When two single-pixel orthogonal steps form a diagonal, the extra middle corner pixel is restored to its pre-visit color, preserving artwork underneath. Both left and secondary-color pencils support it, including mirrored drawing. A complete stroke remains one undo step. Straight strokes, dots, and existing artwork are preserved. The option is disabled for larger brushes and other tools; erasers and fill retain their normal behavior. The choice is remembered in local Godot editor metadata for each project.

Beside Brush Size, set **Right Click → Eraser** to erase with the right mouse button while keeping the current tool for left-click. It uses the same brush size, shape, and mirror setting, including when Fill or Picker is selected. Alt-click remains a color pick. Switch to **Secondary Color** to paint with two colors again; the stored secondary color is preserved. Both colors can still be saved to palettes in eraser mode. This preference is remembered in Godot's local editor metadata for each project.

## Select and move part of a sprite

Choose **Rectangle Selection (M)** or **Lasso Selection (L)** in the tool row. Drag around the part you want to reposition, then release to finish the shape. For example, outline an ear with the lasso. Drag inside the completed selection to move it; the cursor changes to a move cursor inside the selection. The contextual toolbar replaces brush controls while selecting.

The live preview cuts the selected pixels from their original position and shows them at their new position. Release to commit one undoable move. Transparent holes preserve artwork underneath the destination, and partial-alpha pixels retain their exact RGBA values. Overlapping moves use an independent copy of the selected pixels, preventing smearing. Movement stays within the canvas bounds so selected pixels cannot be clipped away.

- **Arrows** nudge by one source pixel; **Shift+arrows** nudge by ten. Each nudge is undoable.
- **Esc**, **right-click**, **Ctrl+D**, or **Deselect** cancel an in-progress move and clear its selection. Selection tools use right-click to deselect even when right-click eraser is enabled.
- **Undo/Redo** during an uncommitted preview cancels that preview first. After release, Undo restores both the original pixels and anything covered at the destination; Redo restores the move.
- Drag outside the current shape to replace it with a new selection. A rectangle includes its endpoint pixels; a lasso selects source pixel centers inside its closed outline, including concave shapes.

Selections apply to the current frame only. Switching tools cancels an uncommitted preview and clears the selection. Switching frames, resizing, importing, and undoing clear selections that refer to an older image. Selection outlines are guides and never appear in PNGs, GIFs, or Godot scene exports. New selections and canceled previews do not alter artwork or add history entries. The current feature moves selected pixels; selection scaling, rotation, and clipboard copy/paste are not included.

## Import a PNG

**Import PNG** defaults to **Single Image**, which imports the whole PNG as one frame at its original dimensions. Nothing is automatically split or resampled. Single-image imports support up to 4096 × 4096 pixels.

For an animation sheet, explicitly choose **Sprite Sheet (Split into Frames)** and enter one cell's width and height. Cells must divide the sheet exactly and are read left-to-right, then down. Opening another file resets the choice to Single Image.

Larger images can use a zoomed-out overview to fit. This only affects the display; PNG pixels stay at their original resolution. At 100% zoom and above, artwork pixels align to whole screen pixels.

## Resize artwork

Click **Resize…** or use **Sprite → Resize…**. Enter custom dimensions or use square presets from 16 through 4096 pixels. **Keep Aspect Ratio** links width and height.

- **Scale Artwork (Nearest Neighbor)** scales every frame with crisp edges.
- **Canvas Bounds (Crop / Pad)** keeps pixel sizes unchanged and adds transparent space or crops edges. Choose one of nine anchors to position existing pixels.

Resize applies to all frames, preserves frame order/FPS, and creates one undo step. Fit is applied afterward. Undo restores cropped details while the editor stays open.

## Animation and onion skin

Use the frame strip to add, duplicate, delete, and reorder frames. Flip or clear the selected frame in the Animation tab. The final frame cannot be deleted.

Set the animation name, FPS, Loop, and Autoplay in the Animation tab. Onion skin shows the previous frame in red and the next in blue at 35% opacity. The first/last frame only shows its available neighbor; there is no wraparound. Guides remain visible over opaque artwork and are never included in exports.

## Export

In the **Export** tab, choose **Export Current Frame PNG**, **Export Sprite Sheet PNG**, or **Export Animated GIF**. **Sprite → Export Image / Animation**, the save icon, and **Ctrl+S** also open the shared export options. Choose a format and an **Export Scale**, then **Choose File**. Sprite Sheet PNG lays all frames horizontally, left to right, with no padding. The dialog shows the sheet dimensions, frame count, and scaled size of each frame.

**1×** keeps the original resolution for game assets. For sharing with people, try **8×** or **16×**: a 32 × 32 sprite becomes 256 × 256 or 512 × 512. Presets include 1×, 4×, 8×, and 16×; the scale field supports any whole number from 1 through 32. Output dimensions update before saving. Scaling repeats each pixel with nearest-neighbor interpolation, keeping hard edges and transparency. It affects only the exported PNG; your working canvas, history, and AnimatedSprite2D exports keep their original resolution. Exports over 64 million pixels are blocked before allocating the enlarged image; reduce scale or export one frame.

PNG does not retain frame dimensions, animation name, FPS, or looping settings. When reimporting a sheet, select Sprite Sheet and enter the original cell dimensions.

For a scaled sheet, use the scaled cell dimensions when reimporting (for example, original 32 × 32 frames exported at 8× use 256 × 256 cells). Keep a 1× export for continued editing at the original resolution.

**Animated GIF** exports every frame in order, at the Animation tab's FPS, with its Loop setting (infinite loop or play once). Scaling uses crisp repeated pixels just like PNG. The encoder is part of the addon; no external software, Python, or network access is required. Full-frame disposal prevents transparent areas leaving trails from previous frames.

GIF timing uses hundredths of a second; frame delays distribute rounding error to approximate the chosen FPS. GIF supports up to 255 opaque colors plus transparency per frame here: colors are exact within that limit; higher-color frames use a deterministic 252-color palette without dithering. Alpha below 50% becomes transparent, and other pixels become opaque. PNG preserves full RGBA. GIF exports are limited to 64 million total scaled animation pixels and 65535 pixels per side.

GIF is a sharing export and is not supported by this addon's PNG importer. It leaves the original artwork's unexported indicator active. Keep a PNG sprite sheet or native Godot scene as well before closing the editor. GIF files are written via a temporary file; failed exports preserve an existing destination.

**Add to Scene** inserts an AnimatedSprite2D under the open scene root, with editor undo/redo and proper ownership. Save that scene in Godot to keep it. While in Pixel Studio, history keys edit artwork; switch to 2D to undo the scene insertion.

**Export Scene** saves a reusable native `.tscn` with an AnimatedSprite2D root, embedded pixel textures, frame order, FPS, Loop/Autoplay, and nearest filtering. It needs no external PNG dependency. Later canvas edits do not alter an earlier exported node/scene. These options use SpriteFrames playback, not an AnimationPlayer timeline.

An asterisk means unexported changes, including animation settings. New/Import ask before replacing those changes. There is no proprietary artwork document format. PNG recovery protects local unexported sessions, while Export creates the permanent files you can share or move between projects. Exporting a sharing copy or one frame from an animation leaves the indicator active.

## Example

`examples/lab_bot.png` contains four horizontal frames, each 16 × 16 pixels, at 8 FPS. Import as a Sprite Sheet with 16 × 16 cells and click Select All. Open `examples/lab_bot.tscn` and run the current scene to see the same art playing in an ordinary AnimatedSprite2D.

## Limits and verification

One paint layer per frame; 1–4096 pixels per side; up to 512 frames and 67,108,864 total animation pixels. Undo retains up to 32 steps within a 128 MiB snapshot budget. No selection transforms/clipboard, shape drawing tools, GIF import, per-frame timing, or automatic editing of an existing AnimatedSprite2D yet.

The standard suite passes 76 checks. Large-image import/export passes 20 checks. GPU-rendered grid and navigation checks pass 21 and 14 checks respectively. An additional 14 cursor-zoom checks cover anchor accuracy, edge bounds, Fit recentering, ignored middle drags, and faint checker contrast. These include ignored middle-button drags, minimum zoom, removal of the inner clipping window, stable checker tiles, and preserved dark surroundings.

The demo-readiness suite adds 30 checks of no-op history, scanline fill versus 40 reference fixtures, cache reuse and release, incremental selection previews, failed file replacement, native control states, playback timing, palette focus, and onion reuse. Its GPU mode adds a smaller-window layout check. The real-editor integration suite passes 24 checks of native icons/font/layout, undo routing, and recovery save/close hooks. Five additional editor checks verify resource UID stability and resolution after scene replacement. `benchmark_editor.gd` reports timings without hardware-dependent pass thresholds.

The project-palette suite passes 28 checks covering native UI actions, both drawing colors, stacked sections, RGBA round trips, project isolation, protected Labs colors, independent duplicates, saved renames/deletions, and preservation of files and memory when validation or writes fail. Running it with the GPU renderer and `-- --save-preview` adds three pixel checks proving exact swatch color and unchanged interiors after selection. Twelve mouse-mode checks cover secondary painting, right erasing, brush size, tool preservation, and artwork undo/redo.

Nineteen PNG-scale checks cover current-frame and sheet dimensions, exact nearest-neighbor colors and alpha, unchanged source pixels and history, 1× compatibility, native export-dialog routing, and oversized-export validation.

Fifteen GIF checks cover encoder output, scaled sheets, quantization, protected source state, format routing, and failed writes. An optional independent Pillow decoder suite adds 15 checks of actual decoded pixels, dictionary resets, scaled dimensions, frame order, transparency disposal, loop metadata, 8 FPS timing, and palette reduction. Run `test_gif.gd` first, then `python tests/verify_gif.py` if Pillow is installed. These are development checks; the addon has no Python dependency.

Nineteen pixel-perfect checks exercise real mouse strokes, corner cleanup, underlying-pixel restoration, undo/redo, straight lines, dots, fast diagonals, mirrored overlap, secondary ink, and unchanged larger brushes and erasers. Twenty-five builder checks cover hue relationships, ordered shading luminance, neutral bases, preset counts, preview controls, cancellation, persistence, editable copies, and unchanged artwork. The builder also runs with the GPU renderer for layout inspection (`-- --save-preview`).

Thirty-one selection checks cover rectangle/lasso input, concave masks, live previews, exact alpha, transparent holes, overlapping moves, canvas bounds, outside releases, cancellation, undo/redo, nudging, right-click eraser isolation, and tool/frame transitions. GPU mode adds a texture-pixel check. New suites add 23 input-lifecycle, 19 dialog-layout, 31 project-workflow, 30 recovery-storage, and 23 recovery-lifecycle checks, including interrupted writes, corrupt data, checksum validation, and modal cancellation.

```text
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/test_large_import.gd
godot --headless --path . --script res://tests/test_palettes.gd
godot --headless --path . --script res://tests/test_mouse_modes.gd
godot --headless --path . --script res://tests/test_png_scale.gd
godot --headless --path . --script res://tests/test_gif.gd
godot --headless --path . --script res://tests/test_pixel_perfect.gd
godot --headless --path . --script res://tests/test_palette_builder.gd
godot --headless --path . --script res://tests/test_selection.gd
godot --headless --path . --script res://tests/test_demo_readiness.gd
godot --headless --path . --script res://tests/test_input_lifecycle.gd
godot --headless --path . --script res://tests/test_dialog_layout.gd
godot --headless --path . --script res://tests/test_project_workflows.gd
godot --headless --path . --script res://tests/test_recovery_store.gd
godot --headless --path . --script res://tests/test_recovery_lifecycle.gd
godot --path . --rendering-method gl_compatibility --script res://tests/benchmark_editor.gd
godot --path . --rendering-method gl_compatibility --script res://tests/test_grid_render.gd
godot --path . --rendering-method gl_compatibility --script res://tests/test_background_render.gd
godot --path . --rendering-method gl_compatibility --script res://tests/test_onion_render.gd
godot --path . --rendering-method gl_compatibility --script res://tests/test_cursor_zoom.gd
```

## Source and license

`plugin.gd` handles editor integration and native layout persistence; `studio.gd` builds the workbench; `canvas.gd` draws and handles input; `document.gd` owns pixels, history, and exports; `frame_cache.gd` manages reusable textures and thumbnails; `atomic_file.gd` handles complete-file replacement and recovery copies. `checker.gd` and `preview.gd` handle transparency presentation. `palette_panel.gd` provides the native palette controls and `palette_store.gd` handles project-local persistence.

MIT license; see `LICENSE`. This is original addon code inspired by common pixel-editor workflows, with no Piskel code, artwork, or branding bundled.

`recovery_store.gd` manages validated PNG recovery generations. Native scene identity handling uses Godot's [ResourceSaver](https://docs.godotengine.org/en/stable/classes/class_resourcesaver.html) and [ResourceUID](https://docs.godotengine.org/en/stable/classes/class_resourceuid.html) APIs.

`gif_encoder.gd` implements GIF89a with indexed local palettes and LZW compression using early dictionary clears. Format reference: [GIF89a specification](https://www.w3.org/Graphics/GIF/spec-gif89a.txt).

## Larger sheets and optional Frames panel

Use the native **Frames** switch in the top toolbar to hide or show the bottom frame strip. Hiding it expands the canvas without changing artwork, animation, zoom, or undo history. Godot remembers the choice per project. Animation preview/export still work while the strip is hidden.

Editing and recovery now support up to **4096 × 4096 per frame**, **512 frames**, and **67,108,864 total source pixels** (256 MiB of raw RGBA before history, textures, and temporary copies). These limits apply together. Large sheets, such as 8192 × 4096, can be split explicitly into frame cells. PNG export remains capped at 64 million output pixels; GIF keeps its existing output limits. Larger documents require more memory and can take longer to save or recover.

## Readable rulers and sheet import in 0.11.1

Ruler text uses the native editor font size with adaptive, non-overlapping tick spacing at overview zoom. The vertical ruler rotates labels to keep full values readable in its narrow band. Ruler bands and usable canvas margins follow font metrics.

Sprite-sheet import supports either cell width/height or columns/rows. Rulers retain their adaptive spacing and native editor typography.


## Visual sheet picker in 0.12.0

Open **Import PNG**, choose a file, and switch to **Sprite Sheet**. The preview displays the source with a slicing grid. Set **Horizontal / Vertical** counts or **Size X / Y** in pixels, then click or drag over the cells to import. Click selected cells again to deselect them; **Select All** and **Select None** handle the entire grid.

Numbered highlights show the resulting animation order. Choose **As Selected**, **By Row**, or **By Column**. **Separation X / Y** skips gutters between cells, and **Offset X / Y** skips the outer margin. Size-based slicing permits unused trailing margins. Count-based slicing requires equal divisions after spacing and offset. Changing the layout clears the selection to prevent stale crops.

Use the mouse wheel to zoom around the cursor, middle mouse to move this preview, and **Fit** to see the whole sheet. This preview navigation does not enable panning in the drawing canvas. Import stays disabled until frames are selected. Only those cells become frames, with exact source pixels and one undo action; selected empty cells are retained. Cancel preserves current artwork. New files still start as **Single Image**.

The dialog uses Godot's inherited editor theme, fonts, icons, spin controls, and confirmation buttons. Limits remain 4096 pixels per frame side, 512 selected frames, and 67,108,864 source/document pixels. Preview textures are capped at 4096 on their longest side for large sheets; imported crops always use the original source. Automatic trimming and irregular sprite detection are not included.


## Auto Slice in 0.12.1

The **Auto Slice** button below Offset estimates a regular grid from background gaps. It uses the top-left pixel as the background reference, supports transparency and nearly uniform opaque backgrounds, and scans the original source in a cancellable worker. The detected grid resets Separation and Offset to zero and clears selection. Review the preview, then select cells and import as usual.

Auto Slice does not import or modify artwork. Manual settings/selection changes, a new file, or closing the dialog invalidate a pending result. Blank images, unsupported sizes, or counts that cannot divide the source evenly retain the existing manual grid and selection. Touching sprites, internal gaps, missing entire rows/columns, busy backgrounds, and irregular atlases may need manual grid settings. The button estimates a uniform grid; it does not trim individual sprites.


## Native import layout in 0.12.2

The frame picker now follows the built-in SpriteFrames dialog's layout more closely: Frame Order, Select All/None and a settings-collapse arrow lead the top row; compact zoom controls and a live percentage float over the preview. Horizontal/Vertical counts and vertically paired Size, Separation and Offset fields occupy a narrow sidebar, with pixel units shown in the fields. Auto Slice sits directly below Offset.

The addon-specific Single Image / Sprite Sheet switch is below Auto Slice in the sidebar. File identity is shown in the window title, and feedback appears only for validation errors. Collapsing the sidebar expands the preview and keeps frame selection and artwork intact. The larger default window still clamps to the host viewport. All styling, typography, controls and icons continue to inherit Godot's editor theme.

## 0.12.3

Sharing PNGs and individual animation frame exports keep the working artwork's name. A full-resolution PNG containing the whole piece updates the name after a successful save.

## Update Selected Sprite in 0.13.0

Select one `AnimatedSprite2D` with an existing animation in the current scene. In Pixel Studio, open **Export > Update Selected Sprite**, choose the animation, and click **Replace Frames**. Save the scene to keep the changes. Use Godot's scene undo and redo to reverse or restore the update.

The sprite receives its own `SpriteFrames` resource. Other nodes that share the original resource keep their animations. The selected animation retains its speed, loop mode, and existing per-frame timing by position. Added frames use the default duration.

Use **Project > Tools > Toggle Pixel Studio Sprite Update** to hide or restore the button for the current project. This preference applies to the tool, while scene undo applies to frame replacements.

## Scene undo in 0.13.1

After Add to Scene or Update Selected Sprite, Ctrl+Z and Ctrl+Shift+Z use Godot scene history directly from Pixel Studio. Click back in the workspace or resume editing the artwork to return to artwork history. Focused text fields keep their own undo and redo.
