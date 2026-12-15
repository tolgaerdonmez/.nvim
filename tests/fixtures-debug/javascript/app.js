function double(value) {
  const result = value * 2;
  return result;
}

function main() {
  const start = 21;
  const answer = double(start);
  console.log("answer", answer);
}

if (require.main === module) {
  main();
}

module.exports = { double };
