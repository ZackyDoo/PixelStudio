# Pixel Studio 0.13.1 — Godot editor addon

Place this folder at `addons/pixel_studio` in an existing Godot project. Enable **Pixel Studio** in **Project → Project Settings → Plugins**, then select the **Pixel Studio** workspace beside 2D, 3D, and Script. Keep your game's existing `project.godot`.

To update, export unfinished artwork, disable the addon, close Godot, replace only `addons/pixel_studio`, reopen, and enable the addon again. The addon folder contains its own MIT license. Project palettes live separately at `res://pixel_studio_palettes.cfg` and survive addon replacement.

This folder contains the addon, not a standalone game. For the example project, development tests, benchmark, full instructions, and review, use `Pixel-Studio-0.13.1.zip`.

## Quick controls

| Control | Action |
| --- | --- |
| B / E / F / I | Pencil / eraser / fill / color picker |
| M / L | Rectangle selection / freehand lasso |
| Drag inside a completed selection | Move the selected pixels |
| Arrows / Shift+arrows | Nudge selection 1 / 10 pixels |
| Esc / right-click / Ctrl+D | Deselect or cancel a selection move |
| Ctrl+Z / Ctrl+Shift+Z or Ctrl+Y | Artwork undo / redo |
| Mouse wheel | Zoom at the cursor |
| Ctrl+S | Image / animation export options |

Brush Size includes square/round brushes and Pixel Perfect at 1 px. Right Click can use secondary ink or eraser. Drag-panning stays disabled; Fit restores the full artwork view.

The Palette tab keeps Labs at the top with custom palettes underneath. Left/right-click a swatch to set the corresponding drawing color. Smart Palette Builder previews shading ramps, complementary accents, and limited-color retro presets. Create Palette saves an editable project palette without drawing on the artwork.

## Import and export

Import PNG defaults to the whole image as one frame. Choose Sprite Sheet, set the grid, and select the cells in the visual preview before importing. In Animation, set FPS and Loop.

Export supports current-frame PNG, horizontal sprite-sheet PNG, animated GIF, and native AnimatedSprite2D scenes. Add to Scene needs an open scene. Save that Godot scene to retain the node.

Use 1× PNG for original-resolution editing and 8× or 16× PNG/GIF for larger sharing copies. Scaling keeps pixel edges crisp. GIF reduces high-color images and uses on/off transparency; it is a sharing copy. The addon imports PNG, not GIF.

**PNG recovery is now included.** Unexported work is checkpointed after 1.5 seconds of idle time and flushed on editor save/close and addon shutdown. On reopening Pixel Studio, choose Recover, Discard Recovery (with confirmation), or Cancel to return to 2D and keep the copy. Recovery retains animation settings and source pixels in ordinary PNG frames plus a checksummed manifest under `res://.godot/pixel_studio/recovery`.

Full 1× PNG or native scene exports clear unexported recovery. Scaled PNGs and GIFs are sharing copies and retain the original-resolution unsaved indicator. Animation settings are undoable, and undoing New/Import restores document identity. Exported scenes keep their resource UIDs across replacements.

Recovery is local safety data; clearing `.godot` removes it. Keep exporting permanent PNG sheets or native scenes. Export before updating from older versions, which did not have recovery. There is no proprietary artwork document format.

Tested on Windows in Godot 4.7.1; core/readiness checks also pass in 4.7. No external packages or network access are required. Large GIF exports remain synchronous. See the full package's review for validation scope and known limits.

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
