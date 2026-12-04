export const readable = (name: string) => name.replaceAll('_', ' ').replace(/^./, value => value.toUpperCase())
export const taka = (amount: number) => new Intl.NumberFormat('en-BD', { style: 'currency', currency: 'BDT', maximumFractionDigits: 0 }).format(amount)
export const compactTaka = (value: number) => 'BDT ' + new Intl.NumberFormat('en', { notation: 'compact', maximumFractionDigits: 1 }).format(value)
