/**
 * Validate a GPS route point before writing it to D1.
 * Accuracy remains optional for legacy clients, but when present it must be
 * a finite, non-negative measurement within a deliberately broad legacy cap.
 */
export function validateRoutePoint(point) {
  if (!point || typeof point !== "object" || Array.isArray(point) ||
      typeof point.lat !== "number" || !Number.isFinite(point.lat) ||
      typeof point.lon !== "number" || !Number.isFinite(point.lon) ||
      Math.abs(point.lat) > 90 || Math.abs(point.lon) > 180) {
    throw new Error("Invalid GPS route point");
  }
  if (point.accuracy !== undefined && point.accuracy !== null &&
      (typeof point.accuracy !== "number" || !Number.isFinite(point.accuracy) ||
       point.accuracy < 0 || point.accuracy > 100)) {
    throw new Error("Invalid GPS route accuracy");
  }
  return point;
}
