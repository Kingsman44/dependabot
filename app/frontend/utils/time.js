/**
 * Convert a duration in seconds to a human-readable string.
 *
 * Mirrors Rails' `distance_of_time_in_words` with `include_seconds: true`.
 *
 * @param {number} seconds - duration in seconds (non-negative integer)
 * @returns {string} human-readable duration
 */
export function distanceOfTimeInWords(seconds) {
  const minutes = Math.round(seconds / 60);

  if (minutes <= 1) {
    if (seconds < 5) return "less than 5 seconds";
    if (seconds < 10) return "less than 10 seconds";
    if (seconds < 20) return "less than 20 seconds";
    if (seconds < 40) return "half a minute";
    if (seconds < 60) return "less than a minute";
    return "1 minute";
  }

  if (minutes < 45) return `${minutes} minutes`;
  if (minutes < 90) return "about 1 hour";
  if (minutes < 1440) return `about ${Math.round(minutes / 60)} hours`;
  if (minutes < 2520) return "1 day";
  if (minutes < 43200) return `${Math.round(minutes / 1440)} days`;
  if (minutes < 86400) return `about ${Math.round(minutes / 43200)} months`;
  if (minutes < 525600) return `${Math.round(minutes / 43200)} months`;

  const years = Math.floor(minutes / 525600);
  const remainder = minutes % 525600;

  if (remainder < 131400) return `about ${years} ${years === 1 ? "year" : "years"}`;
  if (remainder < 394200) return `over ${years} ${years === 1 ? "year" : "years"}`;
  return `almost ${years + 1} years`;
}

/**
 * Convert a date string to a human-readable relative time (e.g. "3 hours").
 *
 * @param {string} dateStr - ISO 8601 or parseable date string
 * @returns {string} relative time description (without "ago" suffix)
 */
export function timeAgoInWords(dateStr) {
  const seconds = Math.floor((Date.now() - new Date(dateStr).getTime()) / 1000);
  if (seconds < 60) return "less than a minute";
  const minutes = Math.floor(seconds / 60);
  if (minutes < 60) return `${minutes} minute${minutes === 1 ? "" : "s"}`;
  const hours = Math.floor(minutes / 60);
  if (hours < 24) return `${hours} hour${hours === 1 ? "" : "s"}`;
  const days = Math.floor(hours / 24);
  if (days < 30) return `${days} day${days === 1 ? "" : "s"}`;
  const months = Math.floor(days / 30);
  if (months < 12) return `${months} month${months === 1 ? "" : "s"}`;
  const years = Math.floor(days / 365);
  return `${years} year${years === 1 ? "" : "s"}`;
}
