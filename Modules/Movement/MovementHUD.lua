local MovementHUD = {}

local function hasMethod(value, name)
	if type(value) ~= "table" then
		if typeof and typeof(value) == "Instance" then
			return type(value[name]) == "function"
		end
		return false
	end
	return type(value[name]) == "function"
end

local function resolveArgs(first, second)
	local context = nil
	local options = {}
	if type(first) == "table" then
		if first.config or first.services or first.ui or first.events or first.logger or first.errors or first.cleanup or first.context then
			context = first
		else
			options = first
		end
	end
	if type(second) == "table" then
		options = second
	end
	if context == nil and type(options.context) == "table" then
		context = options.context
	end
	return context, options
end

function MovementHUD.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.optionHumanoid = options.humanoid or options.Humanoid or nil
	self.optionCharacter = options.character or options.Character or nil
	self.optionRoot = options.root or options.rootPart or nil
	self.destroyed = false
	self.data = {
		walkSpeed = nil,
		jumpPower = nil,
		position = nil,
		velocity = nil,
		humanoidAvailable = false,
		rootAvailable = false,
	}

	function self:ResolvePlayer()
		local services = context and context.services
		local player = services and services.LocalPlayer
		if player ~= nil then
			return player
		end
		local players = services and services.Players
		if players ~= nil then
			local ok, value = pcall(function()
				return players.LocalPlayer
			end)
			if ok then
				return value
			end
		end
		return nil
	end

	function self:ResolveCharacter()
		if self.optionCharacter ~= nil then
			return self.optionCharacter
		end
		local player = self:ResolvePlayer()
		if player == nil then
			return nil
		end
		local ok, character = pcall(function()
			return player.Character
		end)
		if ok then
			return character
		end
		return nil
	end

	function self:ResolveHumanoid()
		if self.optionHumanoid ~= nil then
			return self.optionHumanoid
		end
		local character = self:ResolveCharacter()
		if character == nil then
			return nil
		end
		local ok, humanoid = pcall(function()
			if hasMethod(character, "FindFirstChild") then
				return character:FindFirstChild("Humanoid")
			end
			return character.Humanoid
		end)
		if ok then
			return humanoid
		end
		return nil
	end

	function self:ResolveRoot()
		if self.optionRoot ~= nil then
			return self.optionRoot
		end
		local character = self:ResolveCharacter()
		if character == nil then
			return nil
		end
		local ok, root = pcall(function()
			if hasMethod(character, "FindFirstChild") then
				return character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart
			end
			return character.HumanoidRootPart or character.PrimaryPart
		end)
		if ok then
			return root
		end
		return nil
	end

	function self:Sample()
		if self.destroyed then
			return self:GetData()
		end
		self.data.walkSpeed = nil
		self.data.jumpPower = nil
		self.data.position = nil
		self.data.velocity = nil
		self.data.humanoidAvailable = false
		self.data.rootAvailable = false

		local humanoid = self:ResolveHumanoid()
		if humanoid ~= nil then
			local okWalk, walkSpeed = pcall(function()
				return humanoid.WalkSpeed
			end)
			if okWalk and type(walkSpeed) == "number" then
				self.data.walkSpeed = walkSpeed
			end
			local okJump, jumpPower = pcall(function()
				return humanoid.JumpPower
			end)
			if okJump and type(jumpPower) == "number" then
				self.data.jumpPower = jumpPower
			end
			self.data.humanoidAvailable = self.data.walkSpeed ~= nil or self.data.jumpPower ~= nil
		end

		local root = self:ResolveRoot()
		if root ~= nil then
			local okPosition, position = pcall(function()
				if root.CFrame ~= nil then
					return root.CFrame.Position
				end
				return root.Position
			end)
			if okPosition and position ~= nil then
				self.data.position = position
			end
			local okVelocity, velocity = pcall(function()
				if root.AssemblyLinearVelocity ~= nil then
					return root.AssemblyLinearVelocity
				end
				return root.Velocity
			end)
			if okVelocity and velocity ~= nil then
				self.data.velocity = velocity
			end
			self.data.rootAvailable = self.data.position ~= nil or self.data.velocity ~= nil
		end
		return self:GetData()
	end

	function self:Refresh()
		return self:Sample()
	end

	function self:GetData()
		return {
			walkSpeed = self.data.walkSpeed,
			jumpPower = self.data.jumpPower,
			position = self.data.position,
			velocity = self.data.velocity,
			humanoidAvailable = self.data.humanoidAvailable,
			rootAvailable = self.data.rootAvailable,
		}
	end

	function self:GetWalkSpeed()
		return self.data.walkSpeed
	end

	function self:GetJumpPower()
		return self.data.jumpPower
	end

	function self:IsAvailable()
		return self.data.humanoidAvailable
	end

	function self:Destroy()
		self.destroyed = true
		self.context = nil
		table.clear(self.data)
		return true
	end

	self:Sample()
	return self
end

return MovementHUD
