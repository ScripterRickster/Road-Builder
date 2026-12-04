--!nocheck
--[[
	Threads, events and time for the mock engine.

	Time is virtual: it only moves when a test advances it (advance), so a run is deterministic. Event handlers run
	deferred, as in Roblox's default signal behavior: firing queues them, and flush runs the queue (a test flushes after
	every action), each handler in a thread of its own so it may yield (task.wait). Errors in threads are recorded,
	not thrown, as Roblox reports them in the Output: a test fails on any.
]]

local Scheduler = {}
Scheduler.__index = Scheduler

local SignalMT = { __type = "RBXScriptSignal" }
SignalMT.__index = SignalMT
local ConnectionMT = { __type = "RBXScriptConnection" }
ConnectionMT.__index = ConnectionMT

function Scheduler.new()
	local self = setmetatable({
		now = 0,
		frame = 1 / 60,
		queue = {},
		head = 1,
		timers = {},
		errors = {},
		threadCount = 0,
	}, Scheduler)
	self.task = self:makeTaskLibrary()
	return self
end

-- Runs fn(...) in a new thread now (as task.spawn); records an error it raises.
function Scheduler:spawn(fn, ...)
	local co = if type(fn) == "thread" then fn else coroutine.create(fn)
	self:resume(co, ...)
	return co
end

function Scheduler:resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		table.insert(self.errors, debug.traceback(co, tostring(err)))
	end
end

function Scheduler:defer(fn, ...)
	table.insert(self.queue, { fn, table.pack(...) })
end

-- Runs everything queued (and whatever that queues), each in a thread of its own.
function Scheduler:flush()
	local guard = 0
	while self.head <= #self.queue do
		local item = self.queue[self.head]
		self.queue[self.head] = false
		self.head += 1
		guard += 1
		if guard > 200000 then
			error("mock scheduler: events keep firing one another (an endless loop?)")
		end
		local fn, args = item[1], item[2]
		if type(fn) == "thread" then
			if coroutine.status(fn) == "suspended" then
				self:resume(fn, table.unpack(args, 1, args.n))
			end
		else
			self:spawn(fn, table.unpack(args, 1, args.n))
		end
	end
	self.queue, self.head = {}, 1
end

-- Moves time on by dt seconds a frame at a time, resuming the threads and delayed calls due.
function Scheduler:advance(dt)
	local target = self.now + (dt or 0)
	repeat
		self.now = math.min(self.now + self.frame, math.max(target, self.now + self.frame))
		local due = {}
		local keep = {}
		for _, t in self.timers do
			if t.at <= self.now + 1e-9 then
				table.insert(due, t)
			else
				table.insert(keep, t)
			end
		end
		self.timers = keep
		table.sort(due, function(a, b)
			if a.at ~= b.at then
				return a.at < b.at
			end
			return a.seq < b.seq
		end)
		for _, t in due do
			if not t.cancelled then
				if t.thread then
					if coroutine.status(t.thread) == "suspended" then
						if t.wait then
							self:resume(t.thread, self.now - t.start)
						else
							self:resume(t.thread, table.unpack(t.args, 1, t.args.n))
						end
					end
				else
					self:spawn(t.fn, table.unpack(t.args, 1, t.args.n))
				end
			end
		end
		self:flush()
	until self.now >= target - 1e-9
end

local seq = 0
function Scheduler:addTimer(t)
	seq += 1
	t.seq = seq
	table.insert(self.timers, t)
	return t
end

function Scheduler:makeTaskLibrary()
	local sched = self
	local task = {}
	function task.spawn(fn, ...)
		return sched:spawn(fn, ...)
	end
	function task.defer(fn, ...)
		local co = if type(fn) == "thread" then fn else coroutine.create(fn)
		sched:defer(co, ...)
		return co
	end
	function task.delay(t, fn, ...)
		local co = if type(fn) == "thread" then fn else coroutine.create(fn)
		sched:addTimer({ at = sched.now + math.max(t or 0, 0), start = sched.now, thread = co, args = table.pack(...) })
		return co
	end
	function task.wait(t)
		local co = coroutine.running()
		if not coroutine.isyieldable() then
			error("mock: task.wait called where the thread can't yield", 2)
		end
		sched:addTimer({ at = sched.now + math.max(t or 0, sched.frame), start = sched.now, thread = co, wait = true })
		return coroutine.yield()
	end
	function task.cancel(co)
		for _, t in sched.timers do
			if t.thread == co then
				t.cancelled = true
			end
		end
		pcall(coroutine.close, co)
	end
	function task.synchronize() end
	function task.desynchronize() end
	return table.freeze(task)
end

--------------------------------------------------------------------------------
-- Signals (RBXScriptSignal)
--------------------------------------------------------------------------------

function Scheduler:newSignal(name)
	return setmetatable({ _conns = {}, _sched = self, _name = name }, SignalMT)
end

function SignalMT:Connect(fn)
	assert(type(fn) == "function", "Attempt to connect failed: Passed value is not a function")
	local conn = setmetatable({ Connected = true, _fn = fn, _signal = self }, ConnectionMT)
	table.insert(self._conns, conn)
	return conn
end
SignalMT.connect = SignalMT.Connect

function SignalMT:Once(fn)
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function SignalMT:Wait()
	local co = coroutine.running()
	local conn
	conn = self:Connect(function(...)
		conn:Disconnect()
		self._sched:defer(co, ...)
	end)
	return coroutine.yield()
end

-- (mock only) queues every handler with these arguments
function SignalMT:_fire(...)
	if #self._conns == 0 then
		return
	end
	for _, c in table.clone(self._conns) do
		if c.Connected then
			self._sched:defer(c._fn, ...)
		end
	end
end

function SignalMT:_disconnectAll()
	for _, c in self._conns do
		c.Connected = false
	end
	self._conns = {}
end

function ConnectionMT:Disconnect()
	if not self.Connected then
		return
	end
	self.Connected = false
	local list = self._signal._conns
	local i = table.find(list, self)
	if i then
		table.remove(list, i)
	end
end
ConnectionMT.disconnect = ConnectionMT.Disconnect

return Scheduler
