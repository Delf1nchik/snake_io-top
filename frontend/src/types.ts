export type User = {
  id: number
  email: string
  nickname: string
  xp: number
  coins: number
  level: number
}

export type SessionResponse = {
  token: string
  user: User
}

export type FieldErrors = Record<string, string[]>

export type MatchSummary = {
  id: number
  score: number
  kills: number
  max_mass: number
  played_at: string
  xp_earned: number
  coins_earned: number
}

export type ProfileResponse = {
  user: User
  statistics: {
    games_played: number
    best_score: number
    best_mass: number
    total_kills: number
  }
  recent_matches: MatchSummary[]
}

export type Point = { x: number; y: number }

export type FoodSnapshot = {
  id: string
  x: number
  y: number
  color: string
  value: number
  kind?: 'normal' | 'death'
}

export type SnakeSnapshot = {
  id: string
  nickname: string
  type: 'player' | 'bot'
  color: string
  body: Point[]
  angle: number
  mass: number
  score: number
  kills: number
  max_mass: number
  boost: boolean
  alive: boolean
}

export type GameSnapshot = {
  id: string
  user_id: number
  nickname: string
  map: { width: number; height: number }
  tick: number
  status: 'running' | 'finished' | 'abandoned'
  is_dead: boolean
  started_at: string
  snakes: SnakeSnapshot[]
  foods: FoodSnapshot[]
}

export type GameSession = {
  room_id: string
  state: GameSnapshot
}
