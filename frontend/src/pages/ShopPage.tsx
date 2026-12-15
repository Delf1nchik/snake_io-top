import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useState } from 'react'
import { apiRequest } from '../api/client'
import { useAuthStore } from '../store/authStore'
import { Back, Button, Card, Loading, Modal, Notice } from '../components/UI'
import { SnakePreview } from '../components/SnakePreview'

type Skin = { id: number; name: string; color: string; price: number; owned: boolean; active: boolean }
type Catalog = { coins: number; skins: Skin[] }

export function ShopPage() {
  const token = useAuthStore(s => s.token)
  const client = useQueryClient()
  const key = ['skins', token]
  const [inventory, setInventory] = useState(false)
  const [purchase, setPurchase] = useState<Skin>()
  const catalog = useQuery({ queryKey: key, queryFn: () => apiRequest<Catalog>('/skins', { token }), retry: false })
  const action = useMutation({
    mutationFn: (skin: Skin) => apiRequest<Catalog>(`/skins/${skin.id}/${skin.owned ? 'equip' : 'purchase'}`, { method: 'POST', token }),
    onMutate: () => client.cancelQueries({ queryKey: key }),
    onSuccess: data => {
      client.setQueryData(key, data)
      void client.invalidateQueries({ queryKey: ['profile', token] })
    },
    onError: () => void catalog.refetch(),
    onSettled: () => setPurchase(undefined),
  })
  const data = catalog.data
  return <Card className="max-w-5xl">
    <div className="flex items-center justify-between"><Back/><b className="balance">{data?.coins ?? '—'} монет</b></div>
    <h1 className="mt-6 text-3xl font-bold">Скины</h1>
    <div className="my-5 flex gap-2">
      {['Магазин','Инвентарь'].map((name, i) => <Button key={name} aria-pressed={inventory === !!i}
        className={inventory === !!i ? '' : 'secondary'} onClick={() => setInventory(!!i)}>{name}</Button>)}
    </div>
    {catalog.isPending && <Loading/>}
    {catalog.isError && <Notice error>Магазин недоступен. <button onClick={() => void catalog.refetch()}>Повторить</button></Notice>}
    {action.isError && <Notice error>{action.error.message}</Notice>}
    {action.isSuccess && <Notice>{action.variables.name} · {action.variables.owned ? 'Скин выбран' : 'Добавлено в инвентарь'}</Notice>}
    {data && !data.skins.length && <Notice>Каталог пока пуст</Notice>}
    {data && <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
      {data.skins.filter(s => !inventory || s.owned).map(skin => {
        const short = !skin.owned && data.coins < skin.price
        return <article key={skin.id} className={'skin ' + (skin.active ? 'selected' : '')}>
          <SnakePreview name={skin.name} color={skin.color}/>
          <h2>{skin.name}</h2>
          <p>{!skin.price ? 'Бесплатно' : skin.owned ? 'В инвентаре' : skin.price + ' мон.'}</p>
          <Button className={skin.active || short ? 'secondary w-full' : 'w-full'}
            disabled={action.isPending || skin.active || short}
            onClick={() => skin.owned ? action.mutate(skin) : setPurchase(skin)}>
            {skin.active ? '✓ Выбран' : skin.owned ? 'Выбрать' : short ? 'Не хватает монет' : 'Купить'}
          </Button>
        </article>
      })}
    </div>}
    {purchase && <Modal title={'Купить «' + purchase.name + '»?'} close={() => { if (!action.isPending) setPurchase(undefined) }}>
      <SnakePreview name={purchase.name} color={purchase.color}/>
      <div className="flex justify-center gap-2 mt-4">
        <Button className="secondary" disabled={action.isPending} onClick={() => setPurchase(undefined)}>Отмена</Button>
        <Button disabled={action.isPending} onClick={() => action.mutate(purchase)}>Купить за {purchase.price} мон.</Button>
      </div>
    </Modal>}
  </Card>
}
