import { active, branch, collections, description, title, type Field } from './config'

const person = (label = 'Employee'): Field => ({ key: 'employee_id', label, type: 'select', source: 'employees', required: true })
const num = (key: string, label: string, extra: Partial<Field> = {}): Field => ({ key, label, type: 'number', min: 0, step: '0.01', ...extra })
const choice = (key: string, label: string, options: string[], extra: Partial<Field> = {}): Field => ({ key, label, type: 'select', options, required: true, ...extra })

collections.push(
  { key: 'departments', label: 'Departments', group: 'People', columns: ['name', 'role', 'description', 'active'], archive: true,
    fields: [title, choice('role', 'Portal access', ['front_desk', 'housekeeping', 'maintenance', 'restaurant', 'employee']), description, active] },
  { key: 'employees', label: 'Employees', group: 'People', columns: ['name', 'email', 'branch_id', 'department_id', 'designation', 'salary', 'active'], archive: true,
    fields: [title, { key: 'email', label: 'Account email', type: 'email', required: true }, branch,
      { key: 'department_id', label: 'Department', type: 'select', source: 'departments', required: true },
      { key: 'designation', label: 'Designation' }, { key: 'photo', label: 'Photo URL (https)' }, num('salary', 'Monthly salary (BDT)', { required: true }),
      { key: 'hired_on', label: 'Hired on', type: 'date' }, active] },
  { key: 'shifts', label: 'Work schedules', group: 'People', columns: ['employee_id', 'shift_date', 'starts', 'ends', 'note'],
    fields: [person(), { key: 'shift_date', label: 'Date', type: 'date', required: true }, { key: 'starts', label: 'Starts', type: 'time', required: true },
      { key: 'ends', label: 'Ends', type: 'time', required: true }, { key: 'note', label: 'Note' }] },
  { key: 'attendance', label: 'Attendance', group: 'People', columns: ['employee_id', 'work_date', 'status', 'clock_in', 'clock_out', 'note'],
    fields: [person(), { key: 'work_date', label: 'Date', type: 'date', required: true }, choice('status', 'Status', ['present', 'late', 'absent', 'leave']),
      { key: 'clock_in', label: 'Clock in', type: 'time' }, { key: 'clock_out', label: 'Clock out', type: 'time' }, { key: 'note', label: 'Note' }] },
  { key: 'suppliers', label: 'Suppliers', group: 'Inventory', columns: ['name', 'contact_name', 'phone', 'email', 'supplies', 'active'], archive: true,
    fields: [title, { key: 'contact_name', label: 'Contact person' }, { key: 'phone', label: 'Phone', type: 'tel' }, { key: 'email', label: 'Email', type: 'email' }, { key: 'supplies', label: 'Supplies' }, active] },
  { key: 'inventory_items', label: 'Inventory records', group: 'Inventory', columns: ['name', 'branch_id', 'category', 'quantity', 'unit', 'reorder_level', 'supplier_id', 'active'], archive: true,
    fields: [branch, title, choice('category', 'Category', ['food', 'cleaning', 'furniture', 'linen', 'other']), { key: 'unit', label: 'Unit', default: 'unit', required: true },
      num('reorder_level', 'Reorder level', { default: 0, required: true }), { key: 'supplier_id', label: 'Supplier', type: 'select', source: 'suppliers' }, active] },
  { key: 'offers', label: 'Offers and coupons', group: 'Offers and finance', columns: ['code', 'title', 'percent', 'valid_from', 'valid_until', 'member_only', 'active'], archive: true,
    fields: [{ key: 'code', label: 'Coupon code (A–Z, 0–9)', required: true }, { key: 'title', label: 'Title', required: true }, description,
      num('percent', 'Discount %', { min: 1, max: 50, required: true }), { key: 'valid_from', label: 'Valid from', type: 'date' },
      { key: 'valid_until', label: 'Valid until', type: 'date', required: true }, { key: 'member_only', label: 'Members only', type: 'checkbox' }, active] },
  { key: 'membership_tiers', label: 'Membership tiers', group: 'Offers and finance', columns: ['name', 'min_points', 'discount_percent', 'benefits', 'active'], archive: true,
    fields: [{ key: 'id', label: 'Tier slug', required: true, immutable: true }, title, num('min_points', 'Points required', { step: '1', required: true }),
      num('discount_percent', 'Discount %', { max: 50, required: true }), { key: 'benefits', label: 'Benefits', type: 'textarea' }, active] },
  { key: 'expenses', label: 'Operating expenses', group: 'Offers and finance', columns: ['branch_id', 'category', 'amount', 'spent_on', 'note'],
    fields: [branch, choice('category', 'Category', ['utilities', 'supplies', 'marketing', 'rent', 'other']), num('amount', 'Amount (BDT)', { min: 0.01, required: true }),
      { key: 'spent_on', label: 'Date', type: 'date' }, { key: 'note', label: 'Note' }] },
)
