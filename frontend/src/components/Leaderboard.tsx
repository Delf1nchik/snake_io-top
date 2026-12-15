import type { LeaderboardEntry } from '../api/leaderboard'

export function LeaderboardTable({ entries }: { entries: LeaderboardEntry[] }) {
  return (
    <div className="mt-6 overflow-x-auto">
      <table className="w-full text-left text-sm tabular-nums">
        <thead className="text-lime-100/55">
          <tr>
            <th className="px-2 py-3" scope="col">Место</th>
            <th className="px-2 py-3" scope="col">Игрок</th>
            <th className="px-2 py-3 text-right" scope="col">Уровень</th>
            <th className="px-2 py-3 text-right" scope="col">Лучший счёт</th>
            <th className="px-2 py-3 text-right" scope="col">Убийства</th>
          </tr>
        </thead>
        <tbody>
          {entries.map((entry, index) => <tr key={entry.id} className="border-t border-white/10">
            <td className="px-2 py-3 text-lime-100/65">{index + 1}</td>
            <th scope="row" className="px-2 py-3 font-semibold">{entry.nickname}</th>
            <td className="px-2 py-3 text-right">{entry.level}</td>
            <td className="px-2 py-3 text-right font-semibold text-lime-300">{entry.best_score}</td>
            <td className="px-2 py-3 text-right">{entry.total_kills}</td>
          </tr>)}
        </tbody>
      </table>
    </div>
  )
}
