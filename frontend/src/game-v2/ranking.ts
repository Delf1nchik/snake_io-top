import type { Snapshot } from './motion.ts'

export function arenaRanking(state: Snapshot, nickname: string) {
  const rows = [
    { name: nickname, mass: state.snake.mass, player: true },
    ...state.bots.map(bot => ({ name: bot.name, mass: bot.mass, player: false })),
  ]
  return rows.sort((a, b) => b.mass - a.mass)
    .map((row, i) => ({ ...row, rank: i + 1 }))
    .filter(row => row.rank <= 10 || row.player)
}
