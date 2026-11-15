import { useEffect, useState, type ComponentType } from "react";
import type { PocketWatchSceneProps } from "./PocketWatchScene";

type SceneComponent = ComponentType<PocketWatchSceneProps>;

/**
 * Client-only wrapper for the hero 3D pocket watch.
 *
 * Renders nothing during SSR, then dynamically imports the WebGL scene on the
 * client so the heavy @react-three/drei bundle is kept out of the server build.
 */
export function PocketWatchHero() {
  const [Scene, setScene] = useState<SceneComponent | null>(null);

  useEffect(() => {
    let mounted = true;
    import("./PocketWatchScene").then((module) => {
      if (mounted) setScene(() => module.PocketWatchScene);
    });
    return () => {
      mounted = false;
    };
  }, []);

  if (!Scene) return null;

  return <Scene />;
}
