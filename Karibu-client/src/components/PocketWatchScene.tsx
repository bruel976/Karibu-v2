import { Suspense, useRef } from "react";
import { Canvas, useFrame, useThree } from "@react-three/fiber";
import { useGLTF, Center, Html, useProgress } from "@react-three/drei";
import * as THREE from "three";

export type PocketWatchSceneProps = Record<string, never>;

const MODEL_URL = "/montre_a_gousset.glb";

function Loader() {
  const { progress } = useProgress();
  return (
    <Html center>
      <div className="flex flex-col items-center gap-2 text-on-surface-variant">
        <div className="h-6 w-6 animate-spin rounded-full border-2 border-outline-variant border-t-primary" />
        <span className="text-[10px] uppercase tracking-widest">{Math.round(progress)}%</span>
      </div>
    </Html>
  );
}

function PocketWatchModel() {
  const groupRef = useRef<THREE.Group>(null);
  const { scene } = useGLTF(MODEL_URL);
  const { viewport } = useThree();

  // Scale the watch so it remains a focal point without dominating text.
  // Base scale is tuned for desktop; it shrinks slightly on small viewports.
  const baseScale = Math.min(1.2, Math.max(0.7, viewport.width / 7.6));

  useFrame((state) => {
    if (!groupRef.current) return;

    const t = state.clock.elapsedTime;
    const pointer = state.pointer;

    // Elegant pendulum oscillation: left to right around the Z axis.
    groupRef.current.rotation.z = Math.sin(t * 0.55) * 0.22;

    // Very subtle floating up/down.
    groupRef.current.position.y = Math.sin(t * 0.85) * 0.06;

    // Gentle mouse parallax influence (damped).
    const targetRotY = pointer.x * 0.25;
    const targetRotX = pointer.y * 0.12;
    groupRef.current.rotation.y = THREE.MathUtils.lerp(
      groupRef.current.rotation.y,
      targetRotY,
      0.04,
    );
    groupRef.current.rotation.x = THREE.MathUtils.lerp(
      groupRef.current.rotation.x,
      targetRotX,
      0.04,
    );
  });

  return (
    <group ref={groupRef} scale={baseScale}>
      {/* Base orientation correction so the watch face points toward the camera.
          Tune these values if the model loads in a different default pose. */}
      <group rotation={[Math.PI / 4, 0, 0]}>
        <Center>
          <primitive object={scene} />
        </Center>
      </group>
    </group>
  );
}

/**
 * 3D pocket-watch scene rendered with React Three Fiber.
 *
 * Designed to sit as a middle layer inside the hero section: behind the text
 * content but above the background gradient/grid so it reads as a visual focal
 * point without hurting readability.
 */
export function PocketWatchScene() {
  return (
    <div className="pointer-events-none absolute inset-0 z-[1] opacity-90">
      <Canvas
        camera={{ position: [0, 0, 5.5], fov: 42, near: 0.1, far: 20 }}
        dpr={[1, typeof window !== "undefined" ? Math.min(window.devicePixelRatio, 1.5) : 1.5]}
        frameloop="always"
        gl={{
          antialias: true,
          alpha: true,
          powerPreference: "high-performance",
        }}
      >
        {/* Soft base illumination */}
        <ambientLight intensity={0.35} color="#d8eaff" />

        {/* Key light: cool white from upper-right */}
        <directionalLight position={[4, 5, 6]} intensity={1.4} color="#f0f8ff" />

        {/* Rim/highlight light: cyan accent matching the brand palette */}
        <pointLight position={[-4, -2, 4]} intensity={0.9} color="#9cc8ff" distance={14} />

        {/* Warm secondary accent for metal contrast */}
        <pointLight position={[2, -4, 3]} intensity={0.5} color="#8be6bd" distance={12} />

        <Suspense fallback={<Loader />}>
          <PocketWatchModel />
        </Suspense>
      </Canvas>
    </div>
  );
}
