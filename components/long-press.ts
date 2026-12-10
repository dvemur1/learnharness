"use client";

import { useEffect, useMemo, useRef, useState } from "react";
import type { MouseEvent as ReactMouseEvent, PointerEvent as ReactPointerEvent } from "react";

/** How long a finger must rest on a row before its menu opens. */
export const LONG_PRESS_MS = 500;
/** Movement (px) that turns a press into a scroll and cancels it. */
export const LONG_PRESS_SLOP = 10;

type Timers = {
	set: (fn: () => void, ms: number) => unknown;
	clear: (handle: unknown) => void;
};

const browserTimers: Timers = {
	set: (fn, ms) => setTimeout(fn, ms),
	clear: (handle) => clearTimeout(handle as ReturnType<typeof setTimeout>),
};

/**
 * Touch long press, framework-free so it can be tested without a DOM.
 * Only finger touches count: a mouse keeps right-click, a pen keeps its own
 * gestures. The click that follows a fired press is swallowed so lifting
 * the finger doesn't also open the session or toggle the folder.
 */
export function createLongPress<T>(onLongPress: (target: T) => void, timers: Timers = browserTimers) {
	let handle: unknown = null;
	let origin: { x: number; y: number } | null = null;
	let swallowClick = false;

	const cancel = () => {
		if (handle !== null) timers.clear(handle);
		handle = null;
		origin = null;
	};

	return {
		down(pointerType: string, x: number, y: number, target: T) {
			cancel();
			swallowClick = false;
			if (pointerType !== "touch") return;
			origin = { x, y };
			handle = timers.set(() => {
				handle = null;
				origin = null;
				swallowClick = true;
				onLongPress(target);
			}, LONG_PRESS_MS);
		},
		move(x: number, y: number) {
			if (!origin) return;
			if (Math.hypot(x - origin.x, y - origin.y) > LONG_PRESS_SLOP) cancel();
		},
		/** Lift, cancel (the browser took over to scroll) or leaving the row. */
		end: cancel,
		/** Returns true when this click ends a long press and must be dropped. */
		takeClick() {
			const swallow = swallowClick;
			swallowClick = false;
			return swallow;
		},
	};
}

/** Pointer handlers for one row; `onLongPress` gets the row element. */
export function useLongPress<E extends HTMLElement>(onLongPress: (anchor: E) => void) {
	const latest = useRef(onLongPress);
	useEffect(() => { latest.current = onLongPress; });
	const press = useMemo(() => createLongPress<E>((anchor) => latest.current(anchor)), []);
	useEffect(() => press.end, [press]);
	return useMemo(() => ({
		onPointerDown: (e: ReactPointerEvent<E>) => press.down(e.pointerType, e.clientX, e.clientY, e.currentTarget),
		onPointerMove: (e: ReactPointerEvent<E>) => press.move(e.clientX, e.clientY),
		onPointerUp: () => press.end(),
		onPointerCancel: () => press.end(),
		onPointerLeave: () => press.end(),
		onClickCapture: (e: ReactMouseEvent<E>) => {
			if (press.takeClick()) {
				e.preventDefault();
				e.stopPropagation();
			}
		},
	}), [press]);
}

/** True on touchscreens (primary pointer is coarse); follows changes. */
export function useCoarsePointer(): boolean {
	const [coarse, setCoarse] = useState(false);
	useEffect(() => {
		const query = window.matchMedia("(pointer: coarse)");
		const update = () => setCoarse(query.matches);
		update();
		query.addEventListener("change", update);
		return () => query.removeEventListener("change", update);
	}, []);
	return coarse;
}
