// These declarations vanish when compiled, so source lines only match through a source map.
interface Priced {
  price: number;
}

type Doubler = (item: Priced) => number;

export const double: Doubler = (item) => {
  const result = item.price * 2;
  return result;
};

export function main(): void {
  const start: Priced = { price: 21 };
  const answer = double(start);
  console.log("answer", answer);
}

main();
