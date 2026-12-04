import type { Profile } from '../api'

export type Row = Record<string, unknown> & { id: string }
export type Field = {
  key: string
  label: string
  type?: 'text' | 'textarea' | 'number' | 'email' | 'tel' | 'checkbox' | 'date' | 'time' | 'datetime-local' | 'select'
  required?: boolean
  source?: string
  options?: string[]
  default?: string | boolean | number
  min?: number
  max?: number
  step?: string
  immutable?: boolean
  many?: boolean
}
export type Collection = { key: string; label: string; group: string; fields: Field[]; columns: string[]; archive?: boolean }

export const branch: Field = { key: 'branch_id', label: 'Branch', type: 'select', source: 'branches', required: true }
export const active: Field = { key: 'active', label: 'Active', type: 'checkbox', default: true }
export const title: Field = { key: 'name', label: 'Name', required: true }
export const description: Field = { key: 'description', label: 'Description', type: 'textarea' }
export const price: Field = { key: 'price', label: 'Price (BDT)', type: 'number', min: 0, step: '0.01', required: true }
export const collections: Collection[] = [
  { key: 'branches', label: 'Branches', group: 'Properties', columns: ['name', 'city', 'address', 'phone', 'email', 'active'], archive: true,
    fields: [
      { key: 'id', label: 'Branch slug', required: true, immutable: true },
      title, { key: 'city', label: 'City', required: true }, { key: 'address', label: 'Address', required: true },
      { key: 'phone', label: 'Phone', type: 'tel' }, { key: 'email', label: 'Email', type: 'email' }, description,
      { key: 'image', label: 'Photo URL', default: '/images/lobby.webp', required: true }, active,
    ] },
]
export type Role = Profile['role']

export const category: Field = { key: 'category_id', label: 'Category', type: 'select', source: 'categories', required: true }
export const room: Field = { key: 'room_id', label: 'Room', type: 'select', source: 'rooms', required: true }
export const capacity: Field = { key: 'capacity', label: 'Guests per room', type: 'number', min: 1, max: 12, required: true }

export const amenities: Field = { key: 'facility_ids', label: 'Facilities', type: 'select', source: 'facilities', many: true }

collections.push(
  { key: 'categories', label: 'Room categories', group: 'Properties', columns: ['name', 'capacity', 'price', 'active'], fields: [title, description, capacity, price, amenities, active], archive: true },
  { key: 'rooms', label: 'Rooms', group: 'Properties', columns: ['branch_id', 'number', 'category_id', 'active'], fields: [
    branch, category, {key:'number', label:'Room number', required:true}, active,
  ], archive: true },
)

collections.push({ key: 'facilities', label: 'Room facilities', group: 'Properties', columns: ['name', 'description', 'active'], fields: [title, description, active], archive: true })

export const restaurant: Field = {key:'restaurant_id', label:'Restaurant', type:'select', source:'restaurants', required:true}
collections.push(
  { key:'restaurants', label:'Restaurants', group:'Dining', columns:['name','branch_id','hours','active'], fields:[title,branch,description,{key:'hours',label:'Opening hours'},active], archive:true },
  { key:'menu_items', label:'Menu items', group:'Dining', columns:['name','restaurant_id','price','active'], fields:[title,restaurant,description,price,active], archive:true },
)

collections.push({ key:'services', label:'Service catalog', group:'Properties', columns:['name','price','active'], fields:[title,description,price,active], archive:true })
