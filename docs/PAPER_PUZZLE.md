# Procedural torn paper puzzle

Written 2026-12-14 from `procedural_torn_paper_system.md` and the master development prompt.
Nothing in this folder has been run in Godot yet. Only the tear algorithm was checked, in a Python prototype
(450 combinations of count, irregularity and seed: exact tiling of the A4 sheet, every outline simple).
Run the validators below before relying on any of it.

## Files (`scripts/paper_puzzle/`)

| Spec subsystem | File | Responsibility |
|---|---|---|
| Seeds | `pp_seeds.gd` | Derives a random stream from one seed. Each subsystem uses only its own seed. |
| 1. Document content | `doc_gen.gd` | `compose(config, doc_seed)` builds a list of drawing operations in mm (8 templates); `render_ink` rasterises them to an RGBA ink layer. Also `pp_ink.gd`, a small antialiased raster. |
| 2. Appearance and texture | `appearance.gd` | `bake(ink, params, appearance_seed)` composites paper colour, grain, fibres, discolouration, stains, ink fade, wrinkles, folds, water damage, edge ageing and the ink into ONE texture. |
| 3 and 5. Fragmentation, shared edges | `tear_gen.gd` | Voronoi cells clipped to the rectangle. Each boundary between two fragments is roughened once and used by both. The outer rectangle is never torn. Returns polygons, centres, adjacency, boundary ids. |
| 4 and 7. Mesh, UV | `frag_mesh.gd` | Front, back, torn side walls and border side walls as an `ArrayMesh`. `u = x / W`, `v = y / H` in original paper coordinates. |
| 8. Interaction logic | `puzzle_state.gd` | Position, rotation and group of every fragment. Snap test from the original centre offsets and rotations. Rigid group move and rotate. No nodes. |
| 8. Interaction in 3D | `paper_puzzle_view.gd` | One `MeshInstance3D` per fragment. Ray-based pick, drag, rotate, release. Point-in-polygon picking, no colliders. |
| 9 to 11. Seeds, config, data | `paper_puzzle.gd` | Holds the three seeds and the configuration. `generate_document`, `generate_appearance`, `generate_fragments`, `regenerate_all`, `reset`, `reconstruct`, `save_to`, `load_from`. |
| 10. Developer config | `paper_puzzle_demo.gd`, `scenes/paper_puzzle_demo.tscn` | In-game panel with every setting and the required buttons. |

Data flow: `doc seed -> compose -> ink layer`, `appearance seed + ink -> texture` (shared by all fragments),
`tear seed -> polygons + adjacency -> meshes (UV from original coordinates) -> state`.

## Run

Validators (from the project folder, PowerShell):

```
& "C:\Users\Admin\Desktop\Godot_v4.7.2-stable_win64.exe" --headless --path . --script tools/validate_pp_tear.gd
& "C:\Users\Admin\Desktop\Godot_v4.7.2-stable_win64.exe" --headless --path . --script tools/validate_pp_doc.gd
& "C:\Users\Admin\Desktop\Godot_v4.7.2-stable_win64.exe" --headless --path . --script tools/validate_pp_mesh.gd
& "C:\Users\Admin\Desktop\Godot_v4.7.2-stable_win64.exe" --headless --path . --script tools/validate_pp_puzzle.gd
```

Demo: open `scenes/paper_puzzle_demo.tscn` and press F6. Left button drags a fragment, mouse wheel or Q / E rotates
the dragged group. A fragment released near its true neighbour snaps and merges; merged groups move together.

## Acceptance tests (spec section 13)

| Test | Where |
|---|---|
| A. Different documents | `validate_pp_doc.gd` (four seeds differ in content and ink) |
| B. Different tear patterns, boundary preserved | `validate_pp_tear.gd` |
| C. Texture continuity | `validate_pp_mesh.gd` (every front vertex's UV equals its original position); needs a visual check in the demo, "Preview original paper" against the assembled fragments |
| D. Geometry integrity | `validate_pp_tear.gd` (3000 random points each in exactly one fragment, areas sum to the paper), `validate_pp_mesh.gd` |
| E. Reconstruction | `validate_pp_puzzle.gd` (snap, merge, too far, wrong rotation, non-neighbour, full rebuild) |
| F. Reproducibility | tear, doc and puzzle validators |
| G. Seed independence | `validate_pp_puzzle.gd` |

## Known gaps

- Not run in Godot. Expect parse errors or failing checks on the first run; send them back.
- Content types not done: photographs or raster images on the document. Drawings, diagrams, maps, symbols, stamps, signatures and annotations are.
- Handwriting is the printed bitmap font drawn with jitter, slant and joined strokes. It is a placeholder, not real handwriting.
- Torn edges: shared jagged outlines, per-vertex height jitter and a pale side material. No separate fibre mesh.
- Texture generation runs in the main thread. At 512 px wide expect a few seconds; larger takes longer.
- Pooling and caching: the texture is generated once and shared, fragment geometry is not regenerated while playing. No mesh pooling.
- `PlaneMesh` UV orientation for "Preview original paper" is assumed, not checked. If the preview looks mirrored, flip it there.
- Not connected to the test room, the phone photo or the corrupted-file chain. For the chain, `doc_gen.compose` accepts
  `embed: [{x, y, ch, cell}]` to draw chosen letters at chosen positions on the document.

## Git

New: `scripts/paper_puzzle/*.gd` (10 files), `scenes/paper_puzzle_demo.tscn`, `tools/validate_pp_*.gd` (4 files),
`docs/PAPER_PUZZLE.md`, and the `.uid` files Godot generates. Suggested message:
`feat: procedural torn paper puzzle (document, appearance, voronoi tear, 3D fragments, snapping, dev scene)`.
