local MechanicService = {}

function MechanicService.Init() 
	
end

function MechanicService.Start() 
	
end

-- Portal mechanic handler

function MechanicService:SeamlessTeleportPlayer(player, portal_instance : Model, portal_name : Part?, render_position_A : Part?, render_position_B : Part?, portal_exit_name : Part?) -- portals are grouped into models
	local portal = portal_instance.portal_name or portal_instance:FindFirstChild("Portal")
	local portal_render_A = portal_instance.render_position_A or portal_instance:FindFirstChild("RenderPositionA")
	local portal_render_B = portal_instance.render_position_B or portal_instance:FindFirstChild("RenderPositionB")
	local portal_exit = portal_instance.portal_exit_name or portal_instance:FindFirstChild("PortalExit")
	
	local portal_CFrame = portal.CFrame
	local portal_exit_cframe = portal_exit.CFrame
	local portal_render_A_cframe = portal_render_A.CFrame
	local portal_render_B_cframe = portal_render_B.CFrame
	
	local portal_look_vector = portal.CFrame.LookVector
	local portal_render_A_look_vector = portal_render_A.CFrame.LookVector
	local portal_render_B_look_vector = portal_render_B.CFrame.LookVector
	local portal_exit_look_vector = portal_exit.CFrame.LookVector
	
	local character = player.Character
	local humanoid_root_part = character:FindFirstChild("HumanoidRootPart")
end

return MechanicService