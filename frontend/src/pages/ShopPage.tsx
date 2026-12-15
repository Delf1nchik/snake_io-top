import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { useState } from 'react'
import { apiRequest } from '../api/client'
import { useAuthStore } from '../store/authStore'
import { Back, Card, CoinBalance, Loading, Notice } from '../components/UI'
import { PurchaseDialog, ShopTabs, SkinGrid, type Skin } from '../components/ShopView'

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
    <div className="flex items-center justify-between"><Back/><CoinBalance coins={data?.coins}/></div>
    <h1 className="mt-6 text-3xl font-bold">Скины</h1>
    <ShopTabs inventory={inventory} setInventory={setInventory}/>
    {catalog.isPending && <Loading/>}
    {catalog.isError && <Notice error>Магазин недоступен. <button onClick={() => void catalog.refetch()}>Повторить</button></Notice>}
    {action.isError && <Notice error>{action.error.message}</Notice>}
    {action.isSuccess && <Notice>{action.variables.name} · {action.variables.owned ? 'Скин выбран' : 'Добавлено в инвентарь'}</Notice>}
    {data && !data.skins.length && <Notice>Каталог пока пуст</Notice>}
    {data && <SkinGrid skins={data.skins.filter(s => !inventory || s.owned)} coins={data.coins}
      pending={action.isPending} onSelect={skin => skin.owned ? action.mutate(skin) : setPurchase(skin)}/>}
    {purchase && <PurchaseDialog skin={purchase} pending={action.isPending}
      onClose={() => setPurchase(undefined)} onBuy={() => action.mutate(purchase)}/>}
  </Card>
}
