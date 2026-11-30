export const log = (level, msg, extra = {}) =>
  console[level === "error" ? "error" : "log"](JSON.stringify({ level, msg, time: new Date().toISOString(), ...extra }));

export const IS_PROD = process.env.NODE_ENV === "production";
