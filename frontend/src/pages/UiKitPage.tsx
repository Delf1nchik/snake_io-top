import { useState, type FormEvent, type ReactNode } from 'react'
import { LoginForm, RegisterForm } from '../components/AuthForms'
import { ArenaBoard, GameHud, HudStat, MatchEnd } from '../components/GameHud'
import { LeaderboardTable } from '../components/Leaderboard'
import { LevelProgress, LobbyNavigation } from '../components/LobbyNavigation'
import { MatchHistory, ProfileView } from '../components/ProfileView'
import { PurchaseDialog, ShopTabs, SkinGrid, type Skin } from '../components/ShopView'
import { TextField } from '../components/TextField'
import { Back, Button, Card, CoinBalance, Loading, Notice } from '../components/UI'
import type { MatchSummary, ProfileResponse } from '../types'

const sections = [
  ['tokens', 'Цвета и размеры'],
  ['controls', 'Кнопки и поля'],
  ['forms', 'Вход и регистрация'],
  ['profile', 'Меню и профиль'],
  ['leaderboard', 'Глобальный рейтинг'],
  ['shop', 'Магазин и инвентарь'],
  ['arena', 'Арена и результаты'],
  ['feedback', 'Обратная связь'],
]

const colors = [
  ['Фон', 'surface-page', '#090F1A'],
  ['Панель', 'surface-panel', '#111C2C'],
  ['Карточка', 'surface-card', '#1B293E'],
  ['Текст', 'color-lime-50', '#F1F6FF'],
  ['Акцент', 'color-lime-300', '#BDFF66'],
  ['Фокус', 'accent-focus', '#84D9FF'],
  ['Монеты', 'accent-coins', '#FFDA7E'],
  ['Ошибка', 'accent-danger', '#FF97A8'],
]

const match = { id: 1, score: 146, max_mass: 438, kills: 4, xp_earned: 41, coins_earned: 14, played_at: '2026-12-15T13:40:00Z' } satisfies MatchSummary
const profile = {
  user: { id: 1, nickname: 'Иней', email: 'iney@example.test', level: 7, xp: 642, coins: 180 },
  statistics: { games_played: 32, best_score: 184, best_mass: 512, total_kills: 37 },
  recent_matches: [match, { ...match, id: 2, score: 92, max_mass: 254, kills: 2, xp_earned: 25, coins_earned: 9, played_at: '2026-12-14T16:20:00Z' }],
} satisfies ProfileResponse
const entries = [
  { id: 2, nickname: 'Орбита', level: 11, best_score: 296, total_kills: 52 },
  { id: 1, nickname: 'Иней', level: 7, best_score: 184, total_kills: 37 },
  { id: 3, nickname: 'Кедр', level: 5, best_score: 121, total_kills: 19 },
]
const demoSkins: Skin[] = [
  { id: 1, name: 'Лайм', color: '#a3e635', price: 0, owned: true, active: true },
  { id: 2, name: 'Тигр', color: '#f5a440', price: 100, owned: true, active: false },
  { id: 3, name: 'Кобра', color: '#43dcab', price: 140, owned: false, active: false },
  { id: 4, name: 'Галактика', color: '#876cf4', price: 260, owned: false, active: false },
]

export function UiKitPage() {
  const [dialog, setDialog] = useState<'pending' | 'saved' | 'unavailable'>()
  const close = () => setDialog(undefined)
  return (
    <div className="w-full max-w-5xl min-w-0 space-y-6">
      <Card>
        <Back />
        <h1 className="mt-5 text-3xl font-bold">UI Kit Snake.io</h1>
        <p className="mt-2 text-sm text-lime-100/70">Компоненты приложения. Формы, покупки и матч используют демонстрационные данные.</p>
        <nav className="mt-5 flex flex-wrap gap-2" aria-label="Разделы UI Kit">
          {sections.map(([id, title]) => <a key={id} href={'#' + id} className="btn secondary">{title}</a>)}
        </nav>
      </Card>

      <Section index={0}><Tokens /></Section>
      <Section index={1}>
        <div className="flex flex-wrap gap-3">
          <Button>Основная</Button>
          <Button className="secondary">Второстепенная</Button>
          <Button className="danger">Опасное действие</Button>
          <Button data-preview="hover">Hover</Button>
          <Button data-preview="focus">Focus</Button>
          <Button disabled>Недоступна</Button>
          <Button disabled aria-busy="true">Сохраняем…</Button>
        </div>
        <div className="mt-6 grid gap-4 sm:grid-cols-3">
          <TextField label="Обычное поле" placeholder="Ник игрока" />
          <TextField label="Поле с ошибкой" defaultValue="И" error="Введите хотя бы 3 символа" />
          <TextField label="Недоступное поле" value="Только просмотр" disabled />
        </div>
      </Section>
      <Section index={2}><Forms /></Section>
      <Section index={3}>
        <div className="hero"><div><LevelProgress user={profile.user} /><CoinBalance coins={profile.user.coins} /></div></div>
        <LobbyNavigation matches={profile.statistics.games_played} coins={profile.user.coins} local />
        <div className="mt-5"><ProfileView profile={profile} action={<a className="btn" href="#arena">Новый матч</a>} /></div>
        <MatchHistory matches={[]} />
      </Section>
      <Section index={4}><LeaderboardTable entries={entries} /></Section>
      <Section index={5}><Shop /></Section>
      <Section index={6}>
        <div className="kit-arena rounded-2xl border border-white/10">
          <GameHud label="Масса 438.0   ·   Счёт 146   ·   Ускорение вкл." />
          <ArenaBoard rows={[
            { rank: 1, name: 'Орбита', mass: 538, player: false },
            { rank: 2, name: profile.user.nickname, mass: 438, player: true },
            { rank: 3, name: 'Кедр', mass: 316, player: false },
          ]} />
        </div>
        <dl className="mt-4 flex flex-wrap gap-2">
          <HudStat label="Масса" value={438} /><HudStat label="Счёт" value={146} /><HudStat label="Убийства" value={4} />
        </dl>
        <h3 className="mt-6 mb-3 text-lg font-semibold">Матч завершён</h3>
        <div className="flex flex-wrap gap-2">
          <Button onClick={() => setDialog('saved')}>Награды получены</Button>
          <Button className="secondary" onClick={() => setDialog('pending')}>Сохранение результата</Button>
          <Button className="secondary" onClick={() => setDialog('unavailable')}>Награды пока недоступны</Button>
        </div>
        {dialog && <MatchEnd result={{ score: match.score, death_reason: 'body_collision', result: match }}
          saved={dialog === 'saved' ? match : dialog === 'unavailable' ? null : undefined}
          onReplay={close} onMenu={close} onClose={close} />}
      </Section>
      <Section index={7}>
        <Notice>Скин добавлен в инвентарь</Notice>
        <Notice error>Не удалось загрузить рейтинг.</Notice>
        <Loading />
        <Notice>Каталог пока пуст</Notice>
      </Section>
    </div>
  )
}

function Section({ index, children }: { index: number; children: ReactNode }) {
  const [id, title] = sections[index]
  return <section id={id} className="kit-section">
    <Card>
      <h2 className="mb-5 text-2xl font-semibold">{title}</h2>
      {children}
    </Card>
  </section>
}

function Tokens() {
  return <>
    <dl className="grid grid-cols-2 gap-3 sm:grid-cols-4">
      {colors.map(([title, token, hex]) => <div key={token}>
        <span className="kit-swatch" style={{ backgroundColor: 'var(--' + token + ')' }} />
        <dt className="mt-2 text-sm font-semibold">{title}</dt>
        <dd className="text-xs font-mono">{hex}</dd>
      </div>)}
    </dl>
    <div className="mt-6 grid gap-5 md:grid-cols-2">
      <div>
        <h3 className="mb-3 text-lg font-semibold">Типографика</h3>
        <p className="text-xs text-lime-100/70">Manrope, Segoe UI, sans-serif</p>
        <p className="mt-2 text-3xl font-bold">Заголовок · 30 px</p>
        <p className="text-2xl font-semibold">Раздел · 24 px</p>
        <p className="text-lg font-semibold">Подзаголовок · 18 px</p>
        <p className="text-sm">Основной текст · 14 px</p>
        <p className="text-xs">Подпись · 12 px</p>
      </div>
      <div>
        <h3 className="mb-3 text-lg font-semibold">Отступы и форма</h3>
        <div className="flex flex-wrap items-end gap-3">
          {[4, 8, 12, 16, 24, 32].map(size => <div key={size} className="text-center text-xs">
            <span className="mx-auto mb-2 block bg-lime-300/40" style={{ width: size, height: size }} />{size} px
          </div>)}
        </div>
        <div className="mt-4 flex flex-wrap gap-2">
          {[13, 18, 28].map(size => <span key={size} className="border border-white/20 px-3 py-2 text-xs"
            style={{ borderRadius: size }}>{size} px</span>)}
        </div>
        <p className="mt-2 text-xs text-lime-100/70">Радиус кнопки, карточки и панели. Граница 1 px.</p>
      </div>
    </div>
  </>
}

function Forms() {
  const [email, setEmail] = useState('iney@example.test')
  const [password, setPassword] = useState('')
  const [registerEmail, setRegisterEmail] = useState('')
  const [registerPassword, setRegisterPassword] = useState('')
  const [nickname, setNickname] = useState('')
  const [passwordConfirmation, setPasswordConfirmation] = useState('')
  const [submitted, setSubmitted] = useState<'login' | 'register'>()
  const submit = (form: 'login' | 'register') => (event: FormEvent) => {
    event.preventDefault()
    setSubmitted(form)
  }
  return <div className="grid items-start gap-4 md:grid-cols-2">
    <div id="login" className="min-w-0">
      <LoginForm demo email={email} setEmail={setEmail} password={password} setPassword={setPassword} onSubmit={submit('login')} />
      {submitted === 'login' && <Notice>Демонстрационная форма входа заполнена</Notice>}
    </div>
    <div id="register" className="min-w-0">
      <RegisterForm demo email={registerEmail} setEmail={setRegisterEmail} password={registerPassword}
        setPassword={setRegisterPassword} nickname={nickname} setNickname={setNickname}
        passwordConfirmation={passwordConfirmation} setPasswordConfirmation={setPasswordConfirmation}
        onSubmit={submit('register')} />
      {submitted === 'register' && <Notice>Демонстрационная форма регистрации заполнена</Notice>}
    </div>
  </div>
}

function Shop() {
  const [inventory, setInventory] = useState(false)
  const [skins, setSkins] = useState(demoSkins)
  const [coins, setCoins] = useState(180)
  const [purchase, setPurchase] = useState<Skin>()
  const [notice, setNotice] = useState('')
  return <>
    <CoinBalance coins={coins} />
    <ShopTabs inventory={inventory} setInventory={setInventory} />
    <SkinGrid skins={skins.filter(skin => !inventory || skin.owned)} coins={coins} onSelect={skin => {
      if (!skin.owned) {
        setPurchase(skin)
        return
      }
      setSkins(current => current.map(item => ({ ...item, active: item.id === skin.id })))
      setNotice(skin.name + ' · Скин выбран')
    }} />
    {notice && <Notice>{notice}</Notice>}
    {purchase && <PurchaseDialog skin={purchase} onClose={() => setPurchase(undefined)} onBuy={() => {
      setSkins(current => current.map(item => item.id === purchase.id ? { ...item, owned: true } : item))
      setCoins(current => current - purchase.price)
      setNotice(purchase.name + ' · Добавлено в инвентарь')
      setPurchase(undefined)
    }} />}
  </>
}
