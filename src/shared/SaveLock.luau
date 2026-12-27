--!strict
--[[
	SaveLock — pure session-lock and retry rules for PlayerData saves.

	What: reads and writes the session lock field of a saved record, decides
	whether a lock from another session is still live or stale, and gives the
	retry delay after a failed write. No Roblox APIs, so Lune tests the same
	rules the server runs. The lock lives in the save record as
	lock = { token = <string>, at = <unix seconds> }; it is removed again by
	withoutLock when a player leaves or the server closes.
	Reads: config passed in by the caller. No globals.
	Calls: no modules. Pure Luau math only.
]]--

local SaveLock = {}

export type Lock = {
	token: string,
	at: number,
}

function SaveLock.newLock(token: string, now: number): Lock
	return { token = token, at = now }
end

-- Read the lock from a saved record. Returns nil when the record has no lock
-- or the lock is malformed. Unknown extra fields are ignored.
function SaveLock.readLock(record: any): Lock?
	if type(record) ~= "table" then
		return nil
	end
	local lock = record.lock
	if type(lock) ~= "table" then
		return nil
	end
	if type(lock.token) ~= "string" or lock.token == "" then
		return nil
	end
	if type(lock.at) ~= "number" or lock.at ~= lock.at then
		return nil
	end
	return { token = lock.token, at = lock.at }
end

-- True when another session holds a lock that is still fresh. A lock at
-- exactly lockSeconds old, or older, is stale and may be taken over. A record
-- with no lock or a malformed lock is never held.
function SaveLock.isHeldByOther(record: any, token: string, now: number, lockSeconds: number): boolean
	local lock = SaveLock.readLock(record)
	if lock == nil then
		return false
	end
	if lock.token == token then
		return false
	end
	return now - lock.at < lockSeconds
end

-- True when the saved record carries our own lock token.
function SaveLock.isOurs(record: any, token: string): boolean
	local lock = SaveLock.readLock(record)
	return lock ~= nil and lock.token == token
end

-- Return a shallow copy of the record with our lock attached. The original
-- record is not changed. A nil or non-table record gives a fresh record.
function SaveLock.withLock(record: any, token: string, now: number): { [string]: any }
	local nextRecord: { [string]: any } = {}
	if type(record) == "table" then
		for key, value in record do
			nextRecord[key] = value
		end
	end
	nextRecord.lock = SaveLock.newLock(token, now)
	return nextRecord
end

-- Return a shallow copy of the record with the lock field removed. Every other
-- saved field (version, coins, items, units, foundPacks and so on) stays as is.
function SaveLock.withoutLock(record: any): { [string]: any }
	local nextRecord: { [string]: any } = {}
	if type(record) == "table" then
		for key, value in record do
			nextRecord[key] = value
		end
	end
	nextRecord.lock = nil
	return nextRecord
end

-- Seconds to wait before retrying a failed write: saveRetrySeconds *
-- saveRetryGrowth ^ (attempt - 1), capped at saveRetryMaxSeconds.
function SaveLock.retryDelay(config, attempt: number): number
	local step = math.max(0, math.floor(attempt) - 1)
	return math.min(config.saveRetryMaxSeconds, config.saveRetrySeconds * (config.saveRetryGrowth ^ step))
end

return SaveLock
