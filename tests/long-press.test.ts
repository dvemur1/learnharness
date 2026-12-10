import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { createLongPress, LONG_PRESS_MS, LONG_PRESS_SLOP } from "../components/long-press.ts";

/** Manual clock: timers fire only when the test advances time. */
function fakeTimers() {
	let now = 0;
	let next = 0;
	const pending = new Map<number, { at: number; fn: () => void }>();
	return {
		set: (fn: () => void, ms: number) => { const id = ++next; pending.set(id, { at: now + ms, fn }); return id; },
		clear: (handle: unknown) => { pending.delete(handle as number); },
		advance(ms: number) {
			now += ms;
			for (const [id, timer] of [...pending]) {
				if (timer.at <= now) { pending.delete(id); timer.fn(); }
			}
		},
	};
}

function setup() {
	const timers = fakeTimers();
	const fired: string[] = [];
	const press = createLongPress<string>((target) => fired.push(target), timers);
	return { timers, fired, press };
}

describe("touch long press (sidebar row menus)", () => {
	it("fires with the row after the hold and swallows the follow-up click once", () => {
		const { timers, fired, press } = setup();
		press.down("touch", 10, 10, "row-a");
		timers.advance(LONG_PRESS_MS - 1);
		assert.deepEqual(fired, []);
		timers.advance(1);
		assert.deepEqual(fired, ["row-a"]);
		press.end(); // finger lifts
		assert.equal(press.takeClick(), true);
		assert.equal(press.takeClick(), false);
	});

	it("a short tap neither fires nor swallows its click", () => {
		const { timers, fired, press } = setup();
		press.down("touch", 10, 10, "row-a");
		timers.advance(200);
		press.end();
		timers.advance(LONG_PRESS_MS);
		assert.deepEqual(fired, []);
		assert.equal(press.takeClick(), false);
	});

	it("moving past the slop (a scroll) cancels; small jitter does not", () => {
		const { timers, fired, press } = setup();
		press.down("touch", 0, 0, "row-a");
		press.move(LONG_PRESS_SLOP - 1, 0);
		timers.advance(LONG_PRESS_MS);
		assert.deepEqual(fired, ["row-a"]);

		press.down("touch", 0, 0, "row-b");
		press.move(0, LONG_PRESS_SLOP + 1);
		timers.advance(LONG_PRESS_MS);
		assert.deepEqual(fired, ["row-a"]);
	});

	it("pointer cancel (the browser took over) cancels", () => {
		const { timers, fired, press } = setup();
		press.down("touch", 0, 0, "row-a");
		press.end();
		timers.advance(LONG_PRESS_MS);
		assert.deepEqual(fired, []);
	});

	it("mouse and pen presses are ignored (right-click stays the desktop path)", () => {
		const { timers, fired, press } = setup();
		press.down("mouse", 0, 0, "row-a");
		timers.advance(LONG_PRESS_MS);
		press.down("pen", 0, 0, "row-b");
		timers.advance(LONG_PRESS_MS);
		assert.deepEqual(fired, []);
		assert.equal(press.takeClick(), false);
	});

	it("a new press clears a stale swallow from an earlier long press", () => {
		const { timers, press } = setup();
		press.down("touch", 0, 0, "row-a");
		timers.advance(LONG_PRESS_MS);
		press.down("touch", 0, 0, "row-b");
		press.end();
		assert.equal(press.takeClick(), false);
	});
});
