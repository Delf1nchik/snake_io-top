import { Button, Modal } from './UI'
import { SnakePreview } from './SnakePreview'

export type Skin = { id: number; name: string; color: string; price: number; owned: boolean; active: boolean }

export function ShopTabs({ inventory, setInventory }: { inventory: boolean; setInventory: (value: boolean) => void }) {
  return <div className="my-5 flex gap-2">
      {['Магазин','Инвентарь'].map((name, i) => <Button key={name} aria-pressed={inventory === !!i}
        className={inventory === !!i ? '' : 'secondary'} onClick={() => setInventory(!!i)}>{name}</Button>)}
    </div>
}

export function SkinGrid({ skins, coins, pending, onSelect }: {
  skins: Skin[]
  coins: number
  pending?: boolean
  onSelect: (skin: Skin) => void
}) {
  return <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
      {skins.map(skin => {
        const short = !skin.owned && coins < skin.price
        return <article key={skin.id} className={'skin ' + (skin.active ? 'selected' : '')}>
          <SnakePreview name={skin.name} color={skin.color}/>
          <h2>{skin.name}</h2>
          <p>{!skin.price ? 'Бесплатно' : skin.owned ? 'В инвентаре' : skin.price + ' мон.'}</p>
          <Button className={skin.active || short ? 'secondary w-full' : 'w-full'}
            disabled={pending || skin.active || short}
            onClick={() => onSelect(skin)}>
            {skin.active ? '✓ Выбран' : skin.owned ? 'Выбрать' : short ? 'Не хватает монет' : 'Купить'}
          </Button>
        </article>
      })}
    </div>
}

export function PurchaseDialog({ skin, pending, onClose, onBuy }: {
  skin: Skin
  pending?: boolean
  onClose: () => void
  onBuy: () => void
}) {
  return <Modal title={'Купить «' + skin.name + '»?'} close={() => { if (!pending) onClose() }}>
      <SnakePreview name={skin.name} color={skin.color}/>
      <div className="flex justify-center gap-2 mt-4">
        <Button className="secondary" disabled={pending} onClick={onClose}>Отмена</Button>
        <Button disabled={pending} onClick={onBuy}>Купить за {skin.price} мон.</Button>
      </div>
    </Modal>
}
