# Goon

Goon uses one Rojo project per Roblox place. Every project maps `src/`.
Code in `places/<name>/` belongs to that place alone.

## Sync a place

Run a command from the repository root, open the matching place in Studio,
then connect the Rojo plugin to the port in the table.

| Place | Command | Port | Place-specific files |
| --- | --- | --- | --- |
| Main | `rojo serve` | 34872 | `places/main/` |
| Story (example) | `rojo serve places/story` | 34873 | `places/story/` |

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

For example, `places/story/server/Quest.server.luau` runs only on Story
servers. Use `.client.luau` for client scripts and plain `.luau` for modules.
Both the client and server can read `Shared` and `PlaceShared`.

## Add a place

1. Create or open the target place in your Roblox experience. Rojo syncs
   code into the open place. It doesn't create or publish places on Roblox.
2. Copy the Story example to a sibling folder. For a Lobby, run this in
   PowerShell from the repository root while the Story folders are empty.

   ```powershell
   Copy-Item -Recurse places/story places/lobby
   ```

   If Story already has gameplay code, copy just its `default.project.json`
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

## Seamless portals

The Rojo `Client` LocalScript starts `ModuleScripts.MechanicService`. It automatically
registers each Model directly under `Workspace.Mechanics.SeamlessPortal`.
If that folder is absent, it looks under `Workspace.MechanicParts.SeamlessPortal`.
Keep the older standalone portal scripts disabled when running the Rojo client.

```text
Workspace
  Mechanics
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

For custom names, call the service from client code with the actual parts.
Registration enables two-way crossing and can be repeated to update a model.

```luau
local player = game:GetService("Players").LocalPlayer
local client = player:WaitForChild("PlayerScripts"):WaitForChild("Client")
local MechanicService = require(client.ModuleScripts.MechanicService)
local model = workspace.Mechanics.SeamlessPortal.ElevatorPortal
MechanicService:SeamlessTeleportPlayer(player, model, model.Door, nil, nil, model.Landing)
```

The example uses `Door` and `Landing` in place of the two default endpoint names.
Pass the two marker parts in the middle slots to override the default bounds.
Shared rendering and streaming settings live in `ViewportPortal/Config.luau`.
