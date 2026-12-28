# Goon

Goon uses one Rojo project per Roblox place. Every project maps `src/`.
Code in `places/<name>/` belongs to that place alone.

## Sync a place

Run a command from the repository root, open the matching place in Studio,
then connect the Rojo plugin to the port in the table.

| Place | Command | Port | Place-specific files |
| --- | --- | --- | --- |
| Main | `rojo serve` | 34872 | `places/main/` |
| Lobby (example) | `rojo serve places/lobby` | 34873 | `places/lobby/` |

You can run both servers in separate terminals. Check the project name and
review the sync changes before accepting them in Studio.

Main keeps its original baseplate, lighting and sound settings in the root
`default.project.json`. Story leaves those settings and the map to Studio.
A Rojo build includes only mapped content, so keep using the Studio place
for maps built by the team.

## Where code goes

| Used by | Source | Studio destination |
| --- | --- | --- |
| All places | `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` |
| All places | `src/server/` | `ServerScriptService.Server` |
| All places | `src/shared/` | `ReplicatedStorage.Shared` |
| All places | `Packages/` | `ReplicatedStorage.Shared.ExternalLibs` |
| One place | `places/<name>/client/` | `StarterPlayer.StarterPlayerScripts.PlaceClient` |
| One place | `places/<name>/server/` | `ServerScriptService.PlaceServer` |
| One place | `places/<name>/shared/` | `ReplicatedStorage.PlaceShared` |

For example, `places/lobby/server/Quest.server.luau` runs only on Lobby
servers. Both the client and server can read `Shared` and `PlaceShared`.

## Add a place

1. Create or open the target place in your Roblox experience. Rojo syncs
   code into the open place. It doesn't create or publish places on Roblox.
2. Copy the Story example to a sibling folder. For a Lobby, run this in
   PowerShell from the repository root.

   ```powershell
   Copy-Item -Recurse places/template places/lobby 
   ```

   If Template already has gameplay code, copy just its `default.project.json`
   and create empty `client`, `server` and `shared` folders alongside it.
   Keep a `.gitkeep` in each empty folder so a fresh clone can build. 
3. In `places/lobby/default.project.json`, set `name` to `Goon - Lobby` and
   `servePort` to an unused port such as `34874`. All paths are relative to
   this file, so leave the mappings alone. To restrict sync to a published
   place, set `"servePlaceIds": [123456789]` alongside `name`, replacing the
   example number with the **place ID**. Replace any copied Story ID.
4. Run `rojo serve places/lobby` and connect the Lobby Studio window to
   `localhost:34874`. Put Lobby code in the new folder and commit it with
   its project file.

## Shared mechanics

Every place starts the shared `Client` LocalScript and `Server` Script.
The client loads `ReplicatedStorage.Shared.ModuleScripts.MechanicService`.
Each entry in its `MechanicRegistry` points to a module. For a model-based
mechanic, use the folder name under `Workspace.MechanicParts` as the key.
The service calls `new(player, model)` once per model, then `:Start(...)` to
activate or reconfigure it and `:Destroy()` on removal or shutdown.

Action-only modules such as `Lights` have no constructor. From another client
script, call `MechanicService:FlickerLights()` or `MechanicService:OffLights()`
to affect the local player's lights. Tag a PointLight or its direct parent
with `LightPart`. The module looks up tagged lights each time it runs.

### Seamless portals

Place each portal Model directly under `Workspace.MechanicParts.SeamlessPortal`.
The server checks crossings in both directions and moves the character.
Only the server chooses the destination. The `PortalCrossed` event tells the
travelling client to rotate its camera. Clients handle preloading and previews.
Keep older standalone teleport scripts disabled. The Lobby setup script groups
the four old Workspace parts into the empty `ElevatorPortal` at runtime.

```text
Workspace
  MechanicParts
    SeamlessPortal
      ElevatorPortal (Model)
        Portal (Part)
        PortalExit (Part)
        RenderPositionA (Part, optional)
        RenderPositionB (Part, optional)
```

Anchor the parts, disable collisions and set transparency to 1. The entrance
uses the Front face of `Portal`. The exit uses the center of `PortalExit`, with
its Front pointing in the direction of travel. The return opening matches the
entrance size. Place the optional markers at opposite corners of the destination
scenery. Missing or flat bounds use an 80-stud corridor. The aliases
`ViewportElevator`, `PortalRegion_A` and `PortalRegion_B` also work inside a model.

For custom endpoint names, set the model's string attributes `EntranceName`
and `ExitName` in Studio, for example `Door` and `Landing`. Both sides then
resolve the same parts. The optional client call below only configures the view.
It cannot authorize travel or redirect the server to different parts.

```luau
local player = game:GetService("Players").LocalPlayer
local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local MechanicService = require(shared.ModuleScripts.MechanicService)
local model = workspace.MechanicParts.SeamlessPortal.ElevatorPortal
MechanicService:SeamlessTeleportPlayer(player, model, model.Door, nil, nil, model.Landing)
```

The example uses `Door` and `Landing` in place of the two default endpoint names.
Pass the two marker parts in the middle slots to override the default bounds.
In `src/shared/ModuleScripts/Mechanics/ViewportPortal/Config.luau`, set
`SHOW_PREVIEWS = false` for plain teleporters with preloading, or
`ENABLED = false` to turn off travel and previews across all places.
For one model, set its boolean attribute `ShowPreview` or `PortalEnabled`
to false instead.

With `PREDICT_CROSSINGS = true`, the local camera and visible avatar cross
immediately in either direction, even with previews off. The server still
validates the crossing and moves the physical character. Without confirmation
the view returns to the character after `PREDICTION_TIMEOUT` (0.45 seconds).
Set `PREDICT_CROSSINGS = false` to wait for server movement before switching views.

Server checks ignore dead, seated or anchored characters, steps over 12 studs
and repeated crossings within 0.15 seconds. Ordinary character movement still
uses the place's existing network ownership settings. Test in Studio with two
clients and simulated latency to check travel and the camera handoff.
