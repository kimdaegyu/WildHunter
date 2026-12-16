# TASK-095: Stop Dummy Preload From Reading Plugin-Only SurfaceAppearance Maps

- **Owner**: Cursor (Solo — Antigravity Review Pending)
- **Recommended Cursor Model**: `Grok 4.7 High`
- **Fallback Escalation**: Escalate to `Claude Sonnet 5.5` only if `Grok 4.7 High` fails verification after 1 retry on a complex runtime bug.
- **Status**: DONE
- **Pillar**: Infra

## 1. Goal
Lobby boot and dummy-upgrade preload must not read `SurfaceAppearance.ColorMap`, `MetalnessMap`, `NormalMap`, or `RoughnessMap`. Those properties require the Plugin capability and throw `The current thread cannot read 'ColorMap'` from `LobbyWhiteboxAdapter`.

## 2. Scope & Files
### Modify
- `src/ServerScriptService/Server/Adapters/LobbyWhiteboxAdapter.luau`
- `src/StarterPlayer/StarterPlayerScripts/Client/PenWorldController.client.luau`

### Out of Scope
- `PrefabContractRules` mirror flag, dummy facing, cage prefabs, Excel sheets, and combat `DodgeMoveDist` tests.

## 3. Specification
- Server `publishDummyAssetCatalog` may still record `MeshPart.MeshId`, `MeshPart.TextureID`, and `Decal`/`Texture.Texture`.
- It must not read the four SurfaceAppearance map properties.
- Client preload may still pass the `SurfaceAppearance` instance to `ContentProvider:PreloadAsync`, but must not read those map properties.

## 4. Acceptance
- [x] The ColorMap read is gone from both files.
- [x] `verify.ps1` run. StyLua and Selene passed. Lune `FAIL 2/604` is the pre-existing `DodgeMoveDist` 11 vs 15 mismatch, outside this ticket.

## 5. Implementation Result
Server catalog and client preload no longer read `SurfaceAppearance` map properties. `MeshPart.MeshId`, `TextureID`, and `Decal`/`Texture.Texture` are still recorded. The client still passes the `SurfaceAppearance` instance itself to `PreloadAsync`.
