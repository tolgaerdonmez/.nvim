import { describe, expect, it } from "vitest";
import { double } from "./app.js";

describe("double", () => {
  it("handles small prices", () => {
    expect(double({ price: 1 })).toBe(2);
  });

  it("handles large prices (over 99)", () => {
    const value = 100;
    expect(double({ price: value })).toBe(200);
  });
});
