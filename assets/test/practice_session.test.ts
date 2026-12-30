import {describe, expect, it} from "vitest"
import {
  BUILT_TOOLS,
  adjacentBlock,
  blockStatus,
  displayStatus,
  completeBlock,
  completedMinutes,
  createSession,
  markCounted,
  mergeState,
  newerState,
  overlayState,
  nextPending,
  pendingCompletion,
  restartBlock,
  restoreCheckpoint,
  screenWakeWanted,
  sessionKey,
  sessionPlanIds,
  selectBlock,
  setRemaining,
  summaryOf,
  toPracticeBlock,
  toTempoEntries,
  toolWells,
  totalMinutes,
  viewOf,
  type PracticeBlock,
  type SavedState,
} from "../js/practice/session"

function block(id: string, minutes: number, planId: string | null = null): PracticeBlock {
  return {
    id,
    planId,
    position: 0,
    durationMinutes: minutes,
    notes: null,
    tools: [],
    exerciseName: `Exercise ${id}`,
    category: "technique",
    instructions: null,
    clips: [],
  }
}

const blocks = [block("a", 10), block("b", 15), block("c", 5)]
const fresh = () => createSession({date: "2026-12-08", weekday: 2, planId: "plan", blocks})
let n = 0
const uuid = () => `session-${++n}`

describe("session", () => {
  it("starts on the first pending block with full durations", () => {
    const session = fresh()
    expect(session.focusBlockId).toBe("a")
    expect(session.entries.b).toEqual({remainingMs: 900_000, completed: false})
    expect(totalMinutes(session)).toBe(30)
    expect(viewOf(session)).toBe("session")
  })

  it("derives the state text of each block", () => {
    let session = fresh()
    expect(blockStatus(session, "a")).toBe("in_progress")
    expect(blockStatus(session, "b")).toBe("pending")
    session = completeBlock(session, "a")
    expect(blockStatus(session, "a")).toBe("completed")
    expect(blockStatus(session, "b")).toBe("in_progress")
  })

  it("nextPending goes forward and wraps to earlier pending blocks", () => {
    let session = fresh()
    session = completeBlock(session, "b")
    expect(nextPending(session, "a")?.id).toBe("c")
    expect(nextPending(session, "c")?.id).toBe("a")
    session = completeBlock(completeBlock(session, "a"), "c")
    expect(nextPending(session, "c")).toBeNull()
  })

  it("completing moves focus to the next pending block, or opens the summary", () => {
    let session = completeBlock(fresh(), "a")
    expect(session.focusBlockId).toBe("b")
    session = completeBlock(completeBlock(session, "b"), "c")
    expect(viewOf(session)).toBe("summary")
    expect(summaryOf(session)).toEqual({blocks: 3, minutes: 30})
  })

  it("progress follows completed minutes and restart lowers it", () => {
    let session = completeBlock(completeBlock(fresh(), "a"), "c")
    expect(completedMinutes(session)).toBe(15)
    session = restartBlock(session, "a")
    expect(completedMinutes(session)).toBe(5)
    expect(session.entries.a).toEqual({remainingMs: 600_000, completed: false})
    expect(session.focusBlockId).toBe("a")
  })

  it("selecting keeps the time left of the previous block", () => {
    let session = setRemaining(fresh(), "a", 240_000)
    session = selectBlock(session, "c")
    expect(session.focusBlockId).toBe("c")
    expect(session.entries.a.remainingMs).toBe(240_000)
    expect(selectBlock(session, "nope")).toBe(session)
  })

  it("pendingCompletion needs every block completed and counts only uncounted ones", () => {
    let session = completeBlock(completeBlock(fresh(), "a"), "b")
    expect(pendingCompletion(session, uuid)).toBeNull()

    session = completeBlock(session, "c")
    const first = pendingCompletion(session, uuid)!
    expect(first.blocks).toEqual([
      {block_id: "a", duration_minutes: 10},
      {block_id: "b", duration_minutes: 15},
      {block_id: "c", duration_minutes: 5},
    ])
    session = markCounted(session, first)
    expect(pendingCompletion(session, uuid)).toBeNull()

    session = completeBlock(restartBlock(session, "c"), "c")
    const second = pendingCompletion(session, uuid)!
    expect(second.blocks).toEqual([{block_id: "c", duration_minutes: 5}])
    expect(second.session_id).not.toBe(first.session_id)
  })
})

const saved = (overrides: Partial<SavedState> = {}): SavedState => ({
  focus_block_id: "b",
  blocks: {
    a: {remaining_ms: 0, completed: true},
    b: {remaining_ms: 600_000, completed: false},
    c: {remaining_ms: 300_000, completed: false},
  },
  counted_block_ids: [],
  saved_at: "2026-12-08T14:00:00.000Z",
  ...overrides,
})

describe("mergeState", () => {
  it("keeps completed blocks and the saved focus and time", () => {
    const merged = mergeState(fresh(), saved())
    expect(merged.entries.a.completed).toBe(true)
    expect(merged.focusBlockId).toBe("b")
    expect(merged.entries.b.remainingMs).toBe(600_000)
  })

  it("adds a block that was not saved as pending with its full duration", () => {
    const session = createSession({date: "2026-12-08", weekday: 2, planId: "p", blocks: [...blocks, block("d", 7)]})
    expect(mergeState(session, saved()).entries.d).toEqual({remainingMs: 420_000, completed: false})
  })

  it("drops saved entries of removed blocks, also from the counted set", () => {
    const session = createSession({date: "2026-12-08", weekday: 2, planId: "p", blocks: [blocks[0], blocks[2]]})
    const merged = mergeState(session, saved({counted_block_ids: ["a", "b"]}))
    expect(Object.keys(merged.entries).sort()).toEqual(["a", "c"])
    expect(merged.countedBlockIds).toEqual(["a"])
  })

  it("falls back to the first pending block when the focus block was removed", () => {
    const session = createSession({date: "2026-12-08", weekday: 2, planId: "p", blocks: [blocks[0], blocks[2]]})
    expect(mergeState(session, saved()).focusBlockId).toBe("c")
  })

  it("a state saved for another plan's blocks yields all-pending blocks and a valid focus", () => {
    const other = saved({
      focus_block_id: "x",
      blocks: {x: {remaining_ms: 0, completed: true}, y: {remaining_ms: 1_000, completed: false}},
      counted_block_ids: ["x"],
    })
    const merged = mergeState(fresh(), other)
    expect(Object.values(merged.entries).every(entry => !entry.completed)).toBe(true)
    expect(merged.entries.a.remainingMs).toBe(600_000)
    expect(merged.countedBlockIds).toEqual([])
    expect(merged.focusBlockId).toBe("a")
  })

  it("caps the remaining time to a shortened duration", () => {
    const session = createSession({date: "2026-12-08", weekday: 2, planId: "p", blocks: [block("a", 10), block("b", 5), block("c", 5)]})
    expect(mergeState(session, saved()).entries.b.remainingMs).toBe(300_000)
  })
})

describe("saved state choice", () => {
  it("takes the newer state and prefers the local one on a tie", () => {
    const older = saved({saved_at: "2026-12-08T13:00:00.000Z", focus_block_id: "a"})
    const newer = saved({saved_at: "2026-12-08T15:00:00.000Z", focus_block_id: "c"})
    expect(newerState(older, newer)).toBe(newer)
    expect(newerState(newer, older)).toBe(newer)
    expect(newerState(older, saved({saved_at: older.saved_at}))).toBe(older)
    expect(newerState(undefined, null)).toBeNull()
  })

  it("overlays the newer state on the older one's block entries", () => {
    const entry = (remaining_ms: number, completed = false) => ({remaining_ms, completed})
    const older = saved({saved_at: "2026-12-08T13:00:00.000Z", focus_block_id: "a", blocks: {a: entry(0, true), b: entry(5)}})
    const newer = saved({saved_at: "2026-12-08T15:00:00.000Z", focus_block_id: "b", blocks: {b: entry(9)}})
    for (const [local, server] of [[older, newer], [newer, older]] as const) {
      const merged = overlayState(local, server)!
      expect(merged.focus_block_id).toBe("b")
      expect(merged.saved_at).toBe(newer.saved_at)
      expect(merged.blocks).toEqual({a: entry(0, true), b: entry(9)})
    }
    expect(overlayState(undefined, newer)).toBe(newer)
    expect(overlayState(newer, null)).toBe(newer)
    expect(overlayState(undefined, null)).toBeNull()
  })

  it("restores a running timer one second below its checkpoint, never below zero", () => {
    const running = saved({running_since: 1})
    expect(restoreCheckpoint(running).blocks.b.remaining_ms).toBe(599_000)
    expect(restoreCheckpoint(running).running_since).toBeNull()
    const nearZero = saved({running_since: 1, blocks: {b: {remaining_ms: 400, completed: false}}})
    expect(restoreCheckpoint(nearZero).blocks.b.remaining_ms).toBe(0)
    expect(restoreCheckpoint(saved())).toEqual(saved())
  })
})

describe("clips mapping", () => {
  const server = {id: "b1", position: 0, duration_minutes: 10, exercise_name: "X", category: "technique"}

  it("maps server clips to player clips", () => {
    const mapped = toPracticeBlock({
      ...server,
      exercise_id: "e1",
      clips: [{id: "c1", video_id: "dQw4w9WgXcQ", start_seconds: 135, end_seconds: 165, name: "Solo", loop: true}],
    })
    expect(mapped.clips).toEqual([{key: "c1", videoId: "dQw4w9WgXcQ", start: 135, end: 165, name: "Solo", loop: true}])
  })

  it("maps missing or null clips to []", () => {
    expect(toPracticeBlock(server).clips).toEqual([])
    expect(toPracticeBlock({...server, clips: null}).clips).toEqual([])
  })

  it("mergeState keeps the clips of the plan's blocks", () => {
    const withClips = {...block("a", 10), clips: [{key: "c", videoId: "dQw4w9WgXcQ", start: 1, end: 2, name: "n", loop: false}]}
    const session = createSession({date: "2026-12-08", weekday: 2, planId: "p", blocks: [withClips]})
    const merged = mergeState(session, {focus_block_id: "a", blocks: {a: {remaining_ms: 1000, completed: false}}, counted_block_ids: [], saved_at: "2026-12-08T10:00:00Z"})
    expect(merged.blocks[0]?.clips).toHaveLength(1)
  })
})

describe("tablatures mapping (049)", () => {
  const server = {id: "b1", position: 0, duration_minutes: 10, exercise_name: "X", category: "technique"}
  const variation = {label: "Legato", signature: "4/4" as const, measures: 1, tempo_hint: 96, notes: [[1, 1, 5, null]] as [number, number, number, null][]}

  it("keeps the ordered list of tablatures", () => {
    const mapped = toPracticeBlock({...server, tablatures: [{...variation, label: "Position 5", tempo_hint: null}, variation]})
    expect(mapped.tablatures?.map(tab => tab.label)).toEqual(["Position 5", "Legato"])
  })

  it("reads the legacy tablature object as one unlabeled tablature with no hint", () => {
    const mapped = toPracticeBlock({...server, tablature: {tuning: "standard", signature: "3/4", measures: 2, notes: variation.notes}})
    expect(mapped.tablatures).toEqual([{label: null, tempo_hint: null, signature: "3/4", measures: 2, notes: variation.notes}])
  })

  it("maps a missing or null tablatures to null", () => {
    expect(toPracticeBlock(server).tablatures).toBeNull()
    expect(toPracticeBlock({...server, tablatures: null, tablature: null}).tablatures).toBeNull()
  })
})

describe("tempo mapping", () => {
  const server = {id: "b1", position: 0, duration_minutes: 10, exercise_name: "X", category: "technique"}

  it("maps the exercise and tempos of a block", () => {
    const mapped = toPracticeBlock({...server, exercise_id: "e1", start_bpm: 80, target_bpm: 120})
    expect(mapped).toMatchObject({exerciseId: "e1", startBpm: 80, targetBpm: 120})
  })

  it("leaves tempos null when the server did not send them", () => {
    expect(toPracticeBlock(server)).toMatchObject({exerciseId: null, startBpm: null, targetBpm: null})
  })

  it("maps a missing tempo_entries to []", () => {
    const entry = {id: "t", exercise_id: null, exercise_name: "X", bpm: 90, logged_at: "2026-12-08T10:00:00.000000Z"}
    expect(toTempoEntries({})).toEqual([])
    expect(toTempoEntries({tempo_entries: null})).toEqual([])
    expect(toTempoEntries({tempo_entries: [entry]})).toEqual([entry])
  })
})

describe("adjacentBlock", () => {
  it("returns the neighbour in plan order and null at the ends", () => {
    const session = fresh()
    expect(adjacentBlock(session, "b", "prev")?.id).toBe("a")
    expect(adjacentBlock(session, "b", "next")?.id).toBe("c")
    expect(adjacentBlock(session, "a", "prev")).toBeNull()
    expect(adjacentBlock(session, "c", "next")).toBeNull()
  })

  it("has no neighbour in a one-block plan or for an unknown id", () => {
    const one = createSession({date: "2026-12-08", weekday: 2, planId: "plan", blocks: [block("a", 10)]})
    expect(adjacentBlock(one, "a", "prev")).toBeNull()
    expect(adjacentBlock(one, "a", "next")).toBeNull()
    expect(adjacentBlock(fresh(), "zzz", "next")).toBeNull()
    expect(adjacentBlock(fresh(), null, "next")).toBeNull()
  })
})

describe("toolWells", () => {
  const withTools = (tools: string[], bpm: number | null): PracticeBlock => ({
    ...block("t", 10),
    tools,
    startBpm: bpm,
    targetBpm: bpm,
  })

  it("lists the metronome when the block has it and both tempos", () => {
    expect(BUILT_TOOLS).toEqual(["metronome", "tuner", "recorder", "note_reader"])
    expect(toolWells(withTools(["metronome"], 80))).toEqual(["metronome"])
  })

  it("omits the metronome without tempos", () => {
    expect(toolWells(withTools(["metronome"], null))).toEqual([])
  })

  it("orders the wells metronome, tuner, recorder, note reader", () => {
    const all = {...withTools(["note_reader", "recorder", "tuner", "metronome"], 80), exerciseId: "ex-1"}
    expect(toolWells(all)).toEqual(["metronome", "tuner", "recorder", "note_reader"])
  })

  it("gives a block with no exercise the Note Reader well (FR-003)", () => {
    const tools = ["note_reader", "recorder", "tuner", "metronome"]
    expect(toolWells({...withTools(tools, 80), exerciseId: null})).toEqual(["metronome", "tuner", "note_reader"])
    expect(toolWells({...withTools(["note_reader"], null), exerciseId: null})).toEqual(["note_reader"])
  })

  it("drops the recorder when the block has no exercise", () => {
    const tools = ["recorder", "tuner", "metronome"]
    expect(toolWells({...withTools(tools, 80), exerciseId: null})).toEqual(["metronome", "tuner"])
    expect(toolWells({...withTools(tools, 80), exerciseId: "ex-1"})).toContain("recorder")
  })

  it("is empty for a block with no tools", () => {
    expect(toolWells(withTools([], 80))).toEqual([])
  })

  it("never offers fretboard_scales as a tool well (the diagram is material)", () => {
    expect(toolWells(withTools(["fretboard_scales"], null))).toEqual([])
    expect(toolWells({...withTools(["fretboard_scales", "recorder", "tuner", "metronome"], 80), exerciseId: "ex-1"})).toEqual([
      "metronome",
      "tuner",
      "recorder",
    ])
  })

  it("maps the tuning of the load reply: absent or unknown is standard", () => {
    const base = {id: "x", position: 0, duration_minutes: 10, exercise_name: "E", category: "technique"}
    expect(toPracticeBlock(base).tuning).toBe("standard")
    expect(toPracticeBlock({...base, tuning: null}).tuning).toBe("standard")
    expect(toPracticeBlock({...base, tuning: "banjo_g"}).tuning).toBe("standard")
    expect(toPracticeBlock({...base, tuning: "drop_d"}).tuning).toBe("drop_d")
  })

  it("maps the chords of the load reply, absent as []", () => {
    const base = {id: "x", position: 0, duration_minutes: 10, exercise_name: "E", category: "technique"}
    expect(toPracticeBlock(base).chords).toEqual([])
    expect(toPracticeBlock({...base, chords: null}).chords).toEqual([])
    const chords = [{name: "C", starting_fret: 1, strings: [], barre: null}] as never
    expect(toPracticeBlock({...base, chords}).chords).toEqual(chords)
  })

  it("maps the fretboard of the load reply, absent as null", () => {
    const base = {id: "x", position: 0, duration_minutes: 10, exercise_name: "E", category: "technique"}
    expect(toPracticeBlock(base).fretboard).toBeNull()
    expect(toPracticeBlock({...base, fretboard: null}).fretboard).toBeNull()
    const fretboard = {mode: "scale" as const, root: 0, scale: "major" as const, chord: "major" as const, chord_root: 0, extras: [], highlights: [0], strings: [true, true, true, true, true, true], label: "interval" as const, mirrored: false, tuning: "standard" as const}
    expect(toPracticeBlock({...base, fretboard}).fretboard).toEqual(fretboard)
  })
})

describe("displayStatus", () => {
  it("shows the focused block as in progress, even before its timer starts", () => {
    expect(displayStatus(fresh(), "a")).toBe("in_progress")
  })

  it("marks only the first uncompleted block after the focused one as up next", () => {
    const session = fresh()
    expect(displayStatus(session, "b")).toBe("up_next")
    expect(displayStatus(session, "c")).toBe("pending")
  })

  it("skips completed blocks when finding the next one", () => {
    const session = selectBlock(completeBlock(fresh(), "b"), "a")
    expect(displayStatus(session, "b")).toBe("completed")
    expect(displayStatus(session, "c")).toBe("up_next")
  })

  it("selecting a later block leaves earlier blocks pending", () => {
    const session = selectBlock(fresh(), "b")
    expect(displayStatus(session, "a")).toBe("pending")
    expect(displayStatus(session, "b")).toBe("in_progress")
    expect(displayStatus(session, "c")).toBe("up_next")
  })
})

describe("combined session over several plans", () => {
  const plans = [
    {id: "pa", name: "Alpha"},
    {id: "pb", name: "Beta"},
  ]
  const multi = () =>
    createSession({
      date: "2026-12-08",
      weekday: 2,
      planId: null,
      plans,
      blocks: [block("a1", 10, "pa"), block("a2", 5, "pa"), block("b1", 15, "pb")],
    })

  it("toPracticeBlock reads the block's plan_id, null when absent", () => {
    const server = {id: "x", position: 0, duration_minutes: 5, exercise_name: "E", category: "technique"}
    expect(toPracticeBlock({...server, plan_id: "pa"}).planId).toBe("pa")
    expect(toPracticeBlock(server).planId).toBeNull()
  })

  it("the same exercise in two plans stays two independent blocks", () => {
    const session = createSession({
      date: "2026-12-08",
      weekday: 2,
      planId: null,
      plans,
      blocks: [block("x", 10, "pa"), block("y", 10, "pb")],
    })
    const done = completeBlock(session, "x")
    expect(blockStatus(done, "x")).toBe("completed")
    expect(blockStatus(done, "y")).not.toBe("completed")
  })

  it("a session over two plans completes with a null plan_id", () => {
    let session = multi()
    for (const id of ["a1", "a2", "b1"]) session = completeBlock(session, id)
    const completion = pendingCompletion(session, uuid)!
    expect(completion.plan_id).toBeNull()
    expect(completion.blocks).toHaveLength(3)
  })

  it("a recompletion of blocks of one plan carries that plan", () => {
    let session = multi()
    for (const id of ["a1", "a2", "b1"]) session = completeBlock(session, id)
    session = markCounted(session, pendingCompletion(session, uuid)!)
    session = completeBlock(restartBlock(session, "a2"), "a2")
    expect(pendingCompletion(session, uuid)!.plan_id).toBe("pa")
  })

  it("a one-plan session carries its plan id on completion", () => {
    const session = createSession({date: "2026-12-08", weekday: 2, planId: "plan", plans: [{id: "plan", name: "P"}], blocks: [block("a", 10, "plan")]})
    expect(pendingCompletion(completeBlock(session, "a"), uuid)!.plan_id).toBe("plan")
  })

  it("keys: the single plan, or the joined plans; storage keys per block plan", () => {
    expect(sessionKey(multi())).toBe("pa+pb")
    expect(sessionKey(fresh())).toBe("plan")
    expect(sessionPlanIds(multi()).sort()).toEqual(["pa", "pb"])
  })

  it("variation memory keeps one key per plan and block", async () => {
    const memory = await import("../js/practice/variation_memory")
    memory.remember("pa", "2026-12-08", "a1", "Slow")
    memory.remember("pb", "2026-12-08", "a1", "Fast")
    expect(memory.remembered("pa", "2026-12-08", "a1", ["Fast", "Slow"])).toBe(1)
    expect(memory.remembered("pb", "2026-12-08", "a1", ["Fast", "Slow"])).toBe(0)
    memory.forgetSession("pa", "2026-12-08")
    expect(memory.remembered("pa", "2026-12-08", "a1", ["Fast", "Slow"])).toBe(0)
    expect(memory.remembered("pb", "2026-12-08", "a1", ["Slow", "Fast"])).toBe(1)
    memory.forgetSession("pb", "2026-12-08")
  })
})

describe("screenWakeWanted (064)", () => {
  it("is false for no session and for an untouched day", () => {
    expect(screenWakeWanted(null, false)).toBe(false)
    expect(screenWakeWanted(fresh(), false)).toBe(false)
  })

  it("is true while the timer runs and after something was started", () => {
    expect(screenWakeWanted(fresh(), true)).toBe(true)
    expect(screenWakeWanted(setRemaining(fresh(), "a", 599_000), false)).toBe(true)
    expect(screenWakeWanted(completeBlock(fresh(), "a"), false)).toBe(true)
  })

  it("is false on the summary, even with the timer flag set", () => {
    const done = ["a", "b", "c"].reduce((session, id) => completeBlock(session, id), fresh())
    expect(viewOf(done)).toBe("summary")
    expect(screenWakeWanted(done, false)).toBe(false)
    expect(screenWakeWanted(done, true)).toBe(false)
  })

  it("is true for a state restored mid-block", () => {
    const restored = mergeState(fresh(), saved())
    expect(screenWakeWanted(restored, false)).toBe(true)
  })
})
