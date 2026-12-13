# Item models: parameters on server, rendering on client

Three.js r160 is vendored under `web/item-models/` with its MIT license. No CDN,
texture download or image upload is needed for generated items.

## Data flow

`POST /api/v1/novel/item-model/generate` takes `session_id` and an owned `item_id`.
Chat service checks ownership and eligibility: non-equipment quest/world items only. HP/SP consumables always keep their
existing bundled icons and are excluded from generation. It releases the database transaction during generation,
then re-reads and locks the inventory to merge only visual metadata. Quantities,
item names, effects and ownership are not rewritten.

Image service's internal `/api/v1/image/item-model/generate` uses the existing
personal `image_text` route. It validates a bounded `item-mesh-v1` JSON document:
at most 10 known primitives, finite bounded transforms and hexadecimal colors.
It never executes LLM code. A Redis lease deduplicates concurrent requests;
user/descriptor/version-scoped parameters are cached for a year. No image
provider, server raster renderer or R2 upload is invoked.

`visual_model_spec`, `visual_model_key` and `visual_model_source` stay with the
inventory item, including when it is dropped, given away and picked up. Old
uploaded thumbnails are ignored by the client and removed from the inventory on
an idempotent generation request, without another model call.

## Local display

- `ItemModelRaster` projects and shades the same whitelisted primitive meshes
  locally in Flutter. It makes a transparent 320px thumbnail in memory and shares
  up to 64 cached results across backpack, quickbar, drag feedback and ground.
  No network image request is made for generated models. Cache eviction or app
  restart only requires local rendering again, never another LLM call.
- Ground objects stay in the current 2D depth-sorted world. Existing shadows,
  placement validation and pickup rules are retained.
- Item details use the same static local rendering, fitted completely inside the
  preview area. No iframe, rotation gesture or embedded browser is mounted.
  The standalone Three.js viewer remains a development inspection tool only.
- `bamboo.js` and the two bundled sample PNGs are legacy hand-authored prototypes,
  used only for known bamboo items that do not yet have generated parameters.

## Development rendering

An isolated headless Chrome can check Three.js rotation or export local previews:

```sh
npm install --prefix /tmp/yoran-item-render three@0.160.0 playwright@1.57.0
NODE_PATH=/tmp/yoran-item-render/node_modules node tool/item_models/render.cjs /tmp/spec.json
```

Flutter renderer, schema, cache, equipment exclusion and physical transfer tests
live in `test/item_model_raster_test.dart`, `test/novel_item_model_test.dart`, and
backend `tests/test_item_model*.py`. Generated geometry is intentionally simple;
it does not replace detailed authored equipment assets.
