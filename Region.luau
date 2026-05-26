--!strict
--[[
	Region — axis-aligned boxes for fast spatial checks.

	Pure math only: Vector3, CFrame, and numbers. Callers supply values from the world.
]]

export type Region = {
	min: Vector3,
	max: Vector3,
	containsPoint: (self: Region, point: Vector3) -> boolean,
	containsBox: (self: Region, position: Vector3, size: Vector3) -> boolean,
	overlaps: (self: Region, other: any) -> boolean,
	expand: (self: Region, point: Vector3) -> Region,
}

export type OrientedRegion = {
	position: Vector3,
	rotation: CFrame,
	size: Vector3,
	min: Vector3,
	max: Vector3,
	containsPoint: (self: OrientedRegion, point: Vector3) -> boolean,
	containsBox: (self: OrientedRegion, position: Vector3, size: Vector3) -> boolean,
	overlaps: (self: OrientedRegion, other: any) -> boolean,
}

export type RegionLike = Region | OrientedRegion

export type RegionGroup = {
	regions: { RegionLike },
	containsPoint: (self: RegionGroup, point: Vector3) -> boolean,
	containsBox: (self: RegionGroup, position: Vector3, size: Vector3) -> boolean,
}

local function componentMin(a: Vector3, b: Vector3): Vector3
	return Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
end

local function componentMax(a: Vector3, b: Vector3): Vector3
	return Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
end

local function aabbContainsPoint(min: Vector3, max: Vector3, point: Vector3): boolean
	return point.X >= min.X
		and point.X <= max.X
		and point.Y >= min.Y
		and point.Y <= max.Y
		and point.Z >= min.Z
		and point.Z <= max.Z
end

local function aabbOverlaps(minA: Vector3, maxA: Vector3, minB: Vector3, maxB: Vector3): boolean
	return minA.X <= maxB.X
		and maxA.X >= minB.X
		and minA.Y <= maxB.Y
		and maxA.Y >= minB.Y
		and minA.Z <= maxB.Z
		and maxA.Z >= minB.Z
end

local function aabbFromPositionSize(position: Vector3, size: Vector3): (Vector3, Vector3)
	local half = size * 0.5
	return position - half, position + half
end

local function aabbFromOBB(position: Vector3, rotation: CFrame, size: Vector3): (Vector3, Vector3)
	local rx = rotation.RightVector
	local ry = rotation.UpVector
	local rz = -rotation.LookVector
	local e = size * 0.5

	local hx = math.abs(rx.X) * e.X + math.abs(ry.X) * e.Y + math.abs(rz.X) * e.Z
	local hy = math.abs(rx.Y) * e.X + math.abs(ry.Y) * e.Y + math.abs(rz.Y) * e.Z
	local hz = math.abs(rx.Z) * e.X + math.abs(ry.Z) * e.Y + math.abs(rz.Z) * e.Z

	local half = Vector3.new(hx, hy, hz)
	return position - half, position + half
end

local Region = {}
Region.__index = Region

local OrientedRegion = {}
OrientedRegion.__index = OrientedRegion

-- Create a region from an existing min and max corner.
function Region.new(min: Vector3, max: Vector3): Region
	return setmetatable({
		min = min,
		max = max,
	}, Region) :: any
end

-- Return whether a point lies inside this region.
function Region:containsPoint(point: Vector3): boolean
	return aabbContainsPoint(self.min, self.max, point)
end

-- Return whether a world-aligned box (position + size) overlaps this region.
function Region:containsBox(position: Vector3, size: Vector3): boolean
	local boxMin, boxMax = aabbFromPositionSize(position, size)
	return aabbOverlaps(self.min, self.max, boxMin, boxMax)
end

-- Return whether this region overlaps another region.
function Region:overlaps(other: any): boolean
	return aabbOverlaps(self.min, self.max, other.min, other.max)
end

-- Return a new region that also includes the given point.
function Region:expand(point: Vector3): Region
	return Region.new(componentMin(self.min, point), componentMax(self.max, point))
end

function OrientedRegion.new(position: Vector3, rotation: CFrame, size: Vector3): OrientedRegion
	local min, max = aabbFromOBB(position, rotation, size)
	return setmetatable({
		position = position,
		rotation = rotation,
		size = size,
		min = min,
		max = max,
	}, OrientedRegion) :: any
end

-- Return whether a point lies inside this oriented box region.
function OrientedRegion:containsPoint(point: Vector3): boolean
	local delta = point - self.position
	local right = self.rotation.RightVector
	local up = self.rotation.UpVector
	local forward = -self.rotation.LookVector
	local localX = delta:Dot(right)
	local localY = delta:Dot(up)
	local localZ = delta:Dot(forward)
	local half = self.size * 0.5

	return math.abs(localX) <= half.X and math.abs(localY) <= half.Y and math.abs(localZ) <= half.Z
end

-- Return whether a world-aligned box overlaps this region.
-- Conservative by design: compares AABB(OBB) to AABB(box).
function OrientedRegion:containsBox(position: Vector3, size: Vector3): boolean
	local boxMin, boxMax = aabbFromPositionSize(position, size)
	return aabbOverlaps(self.min, self.max, boxMin, boxMax)
end

-- Return whether this region overlaps another region.
-- Conservative by design: compares AABB(OBB) to AABB(other).
function OrientedRegion:overlaps(other: any): boolean
	return aabbOverlaps(self.min, self.max, other.min, other.max)
end

-- Build a region from two opposite corners (order does not matter).
function Region.fromCorners(a: Vector3, b: Vector3): Region
	return Region.new(componentMin(a, b), componentMax(a, b))
end

-- Build a region that encloses every point in the list.
function Region.fromPoints(points: { Vector3 }): Region
	assert(#points > 0, "Region.fromPoints requires at least one Vector3")

	local min = points[1]
	local max = points[1]

	for i = 2, #points do
		local p = points[i]
		min = componentMin(min, p)
		max = componentMax(max, p)
	end

	return Region.new(min, max)
end

-- Build a region from an oriented box (position, rotation, and size).
function Region.fromOBB(position: Vector3, rotation: CFrame, size: Vector3): OrientedRegion
	return OrientedRegion.new(position, rotation, size)
end

-- Merge several regions into one region that encloses all of them.
function Region.union(regions: { RegionLike }): Region
	assert(#regions > 0, "Region.union requires at least one region")

	local min = regions[1].min
	local max = regions[1].max

	for i = 2, #regions do
		local r = regions[i]
		min = componentMin(min, r.min)
		max = componentMax(max, r.max)
	end

	return Region.new(min, max)
end

-- Build a region that encloses every point in the list (alias for fromPoints).
function Region.combine(points: { Vector3 }): Region
	return Region.fromPoints(points)
end

-- Return whether a point lies inside any region in the group.
local function groupContainsPoint(self: RegionGroup, point: Vector3): boolean
	for _, region in self.regions do
		if region:containsPoint(point) then
			return true
		end
	end
	return false
end

-- Return whether a box overlaps any region in the group.
local function groupContainsBox(self: RegionGroup, position: Vector3, size: Vector3): boolean
	for _, region in self.regions do
		if region:containsBox(position, size) then
			return true
		end
	end
	return false
end

-- Group regions so a query passes if any member region matches.
function Region.group(regions: { RegionLike }): RegionGroup
	return {
		regions = regions,
		containsPoint = groupContainsPoint,
		containsBox = groupContainsBox,
	}
end

-- Return the distance between two points, or whether they are within a radius.
function Region.comparePoints(a: Vector3, b: Vector3, radius: number?): (number | boolean)
	local delta = b - a

	if radius == nil then
		return delta.Magnitude
	end

	return delta:Dot(delta) <= radius * radius
end

return Region
