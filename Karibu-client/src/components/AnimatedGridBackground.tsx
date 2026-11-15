import { useEffect, useRef, type RefObject } from "react";

import { cn } from "@/lib/utils";

/**
 * Fine animated grid with a subtle space-time distortion, extracted from the
 * homepage hero ("SpaceTimeGrid"). Lines bend toward the pointer with a damped
 * gaussian falloff and a slow sinusoidal ripple, plus a soft radial glow.
 *
 * Shared visual language of the whole platform:
 * - global layer: default `fixed inset-0 z-0` placement behind every page
 *   (rendered once from the root route, above the body glow blobs and below
 *   the content which sits at `z-index: 1`);
 * - local layer: pass `containerRef` + an `absolute` className to keep the
 *   effect inside an opaque section (homepage hero, error pages).
 *
 * The canvas never intercepts pointer events; it only observes them.
 * Honors `prefers-reduced-motion` by drawing a single static frame.
 */

// Drawing parameters — identical to the hero implementation. Do not fork these
// values without updating the hero so both layers stay in the same universe.
// Colors are read from the design system's CSS variables (--grid-*), so the
// layer follows the active theme: luminous ink on the deep-water dark theme,
// paler ink on the light one.
const GRID_SIZE = 72;
const GRID_STEP = 10;
const LINE_WIDTH = 0.7;
const POINTER_EASING_ACTIVE = 0.075;
const POINTER_EASING_IDLE = 0.035;
const WAVE_SPEED = 0.00045;
const RIPPLE_WAVELENGTH = 0.045;
const RIPPLE_AMPLITUDE = 2.5;
const POINTER_PULL = 0.075;
const POINTER_RADIUS_RATIO = 0.34;
const IDLE_POSITION = { x: 0.5, y: 0.42 } as const;
const MAX_DPR = 1.5;

type GridPalette = {
  line: string;
  glowCore: string;
  glowMid: string;
};

function readGridPalette(): GridPalette {
  const styles = getComputedStyle(document.documentElement);
  const read = (name: string, fallback: string) => styles.getPropertyValue(name).trim() || fallback;
  return {
    line: read("--grid-line", "rgba(159, 196, 255, 0.105)"),
    glowCore: read("--grid-glow-core", "rgba(155, 205, 255, 0.09)"),
    glowMid: read("--grid-glow-mid", "rgba(87, 140, 225, 0.035)"),
  };
}

export type AnimatedGridBackgroundProps = {
  /**
   * Element whose bounds scope the pointer tracking (hero behaviour).
   * When omitted, the whole viewport drives the distortion (global layer).
   */
  containerRef?: RefObject<HTMLElement | null>;
  /** Positioning of the canvas layer. Defaults to the global fixed layer. */
  className?: string;
};

export function AnimatedGridBackground({ containerRef, className }: AnimatedGridBackgroundProps) {
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;

    const context = canvas.getContext("2d");
    if (!context) return;

    const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");

    let frameId = 0;
    let width = 0;
    let height = 0;
    let dpr = 1;
    let palette = readGridPalette();

    const targetRef: { x: number; y: number; active: boolean } = {
      x: IDLE_POSITION.x,
      y: IDLE_POSITION.y,
      active: false,
    };
    const pointerRef: { x: number; y: number; active: boolean } = {
      x: IDLE_POSITION.x,
      y: IDLE_POSITION.y,
      active: false,
    };

    const resize = () => {
      const bounds = canvas.getBoundingClientRect();
      dpr = Math.min(window.devicePixelRatio || 1, MAX_DPR);
      width = bounds.width;
      height = bounds.height;
      canvas.width = Math.floor(width * dpr);
      canvas.height = Math.floor(height * dpr);
      context.setTransform(dpr, 0, 0, dpr, 0, 0);
    };

    const draw = (time: number) => {
      const target = targetRef;
      const pointer = pointerRef;
      const easing = target.active ? POINTER_EASING_ACTIVE : POINTER_EASING_IDLE;
      pointer.x += (target.x - pointer.x) * easing;
      pointer.y += (target.y - pointer.y) * easing;
      pointer.active = target.active || Math.abs(pointer.x - 0.5) > 0.01;

      context.clearRect(0, 0, width, height);
      const cursorX = pointer.x * width;
      const cursorY = pointer.y * height;
      const radius = Math.min(width, height) * POINTER_RADIUS_RATIO;
      const wave = time * WAVE_SPEED;

      const project = (x: number, y: number) => {
        const dx = cursorX - x;
        const dy = cursorY - y;
        const distance = Math.sqrt(dx * dx + dy * dy);
        const falloff = Math.exp(-(distance * distance) / (2 * radius * radius));
        const ripple = Math.sin(distance * RIPPLE_WAVELENGTH - wave) * falloff * RIPPLE_AMPLITUDE;
        return {
          x: x + dx * falloff * POINTER_PULL + (dx / (distance || 1)) * ripple,
          y: y + dy * falloff * POINTER_PULL + (dy / (distance || 1)) * ripple,
        };
      };

      context.lineWidth = LINE_WIDTH;
      context.strokeStyle = palette.line;
      context.beginPath();

      for (let x = -GRID_SIZE; x <= width + GRID_SIZE; x += GRID_SIZE) {
        for (let y = -GRID_SIZE; y <= height + GRID_SIZE; y += GRID_STEP) {
          const point = project(x, y);
          if (y === -GRID_SIZE) context.moveTo(point.x, point.y);
          else context.lineTo(point.x, point.y);
        }
        context.stroke();
        context.beginPath();
      }

      for (let y = -GRID_SIZE; y <= height + GRID_SIZE; y += GRID_SIZE) {
        for (let x = -GRID_SIZE; x <= width + GRID_SIZE; x += GRID_STEP) {
          const point = project(x, y);
          if (x === -GRID_SIZE) context.moveTo(point.x, point.y);
          else context.lineTo(point.x, point.y);
        }
        context.stroke();
        context.beginPath();
      }

      if (pointer.active) {
        const glow = context.createRadialGradient(
          cursorX,
          cursorY,
          0,
          cursorX,
          cursorY,
          radius * 0.42,
        );
        glow.addColorStop(0, palette.glowCore);
        glow.addColorStop(0.45, palette.glowMid);
        glow.addColorStop(1, "rgba(0, 0, 0, 0)");
        context.fillStyle = glow;
        context.fillRect(0, 0, width, height);
      }
    };

    const loop = (time: number) => {
      draw(time);
      frameId = requestAnimationFrame(loop);
    };

    // Mirrors reducedMotion.matches but updates with preference changes, so
    // the pointer handler can skip layout reads while the layer is static.
    let animated = false;

    const handlePointerMove = (event: PointerEvent) => {
      if (!animated) return;
      const bounds = canvas.getBoundingClientRect();
      if (bounds.width === 0 || bounds.height === 0) return;
      targetRef.x = (event.clientX - bounds.left) / bounds.width;
      targetRef.y = (event.clientY - bounds.top) / bounds.height;
      targetRef.active = true;
    };

    const handlePointerLeave = () => {
      targetRef.active = false;
      targetRef.x = IDLE_POSITION.x;
      targetRef.y = IDLE_POSITION.y;
    };

    const start = () => {
      resize();
      animated = !reducedMotion.matches;
      if (!animated) {
        // Reduced motion: one static, gently warped frame — no animation loop.
        draw(0);
        return;
      }
      frameId = requestAnimationFrame(loop);
    };

    const handleMotionPreferenceChange = () => {
      cancelAnimationFrame(frameId);
      start();
    };

    // Re-read the palette and redraw when the active theme flips, so both the
    // animated loop and the static reduced-motion frame stay on-theme.
    const themeObserver = new MutationObserver(() => {
      palette = readGridPalette();
      if (!animated) draw(0);
    });

    start();

    window.addEventListener("resize", resize);
    reducedMotion.addEventListener("change", handleMotionPreferenceChange);
    themeObserver.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ["data-theme"],
    });

    // Hero behaviour tracks the pointer inside its own section; the global
    // layer follows the pointer anywhere in the viewport. The EventListener
    // cast reconciles the Window/HTMLElement addEventListener overloads.
    const moveScope: Window | HTMLElement = containerRef?.current ?? window;
    const leaveScope: HTMLElement = containerRef?.current ?? document.documentElement;
    const onPointerMove = handlePointerMove as EventListener;
    moveScope.addEventListener("pointermove", onPointerMove);
    leaveScope.addEventListener("pointerleave", handlePointerLeave);

    return () => {
      cancelAnimationFrame(frameId);
      window.removeEventListener("resize", resize);
      reducedMotion.removeEventListener("change", handleMotionPreferenceChange);
      themeObserver.disconnect();
      moveScope.removeEventListener("pointermove", onPointerMove);
      leaveScope.removeEventListener("pointerleave", handlePointerLeave);
    };
  }, [containerRef]);

  return (
    <canvas
      ref={canvasRef}
      aria-hidden="true"
      className={cn("pointer-events-none fixed inset-0 z-0 h-full w-full", className)}
    />
  );
}
