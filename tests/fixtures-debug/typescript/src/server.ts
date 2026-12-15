interface State {
  counter: number;
}

const state: State = { counter: 0 };

setInterval(() => {
  state.counter += 1;
}, 200);
