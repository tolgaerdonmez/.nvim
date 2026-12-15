const { double } = require("./app");

describe("double", () => {
  test("handles small numbers", () => {
    expect(double(1)).toBe(2);
  });

  test("handles large numbers", () => {
    const value = 100;
    expect(double(value)).toBe(200);
  });
});
