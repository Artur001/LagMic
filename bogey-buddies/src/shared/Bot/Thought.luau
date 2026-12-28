--!strict
--[[
	Work that can be put down at any moment and picked up again. A bot may think for about a millisecond per frame, so a
	long search is written as if it ran in one go, and calls pause() often.
]]

export type Thought = {
	thread: thread,
	deadline: number,
	done: boolean,
}

local Thought = {}

--[[
	work(pause, wait): pause() returns at once while there is time left in this frame; wait() always puts the work down
	until the next call, for searches that need the world to move on.
]]
function Thought.new(work: (pause: () -> (), wait: () -> ()) -> ()): Thought
	local thought: Thought
	local function wait()
		coroutine.yield()
	end
	local function pause()
		if os.clock() >= thought.deadline then
			coroutine.yield()
		end
	end
	thought = {
		thread = coroutine.create(function()
			work(pause, wait)
		end),
		deadline = 0,
		done = false,
	}
	return thought
end

-- Goes on until the work is done or os.clock() has reached the deadline. Returns true when it is done.
function Thought.continue(thought: Thought, deadline: number): boolean
	if not thought.done then
		thought.deadline = deadline
		local ok, message = coroutine.resume(thought.thread)
		if not ok then
			error(`{message}\n{debug.traceback(thought.thread)}`, 0)
		end
		thought.done = coroutine.status(thought.thread) == "dead"
	end
	return thought.done
end

return Thought
