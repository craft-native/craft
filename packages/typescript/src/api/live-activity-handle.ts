export interface TypedLiveActivityHandle<State, EndOptions = never> {
  readonly id: string
  update(state: State): Promise<void>
  end(finalState?: State, options?: EndOptions): Promise<void>
}

export function createLiveActivityHandle<State, EndOptions = never>(
  id: string,
  update: (state: State) => Promise<void>,
  end: (finalState?: State, options?: EndOptions) => Promise<void>,
): TypedLiveActivityHandle<State, EndOptions> {
  return {
    id,
    update,
    end,
  }
}
