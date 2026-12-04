import type { ComponentType } from 'react'
import { ReservationsPage } from '../page-reservations'
import { AnalyticsPage } from '../page-analytics'
import { RevenuePage } from '../page-revenue'
import { HousekeepingPage } from '../page-housekeeping'
import { FoodOrdersPage, GuestRequestsPage, ServiceRequestsPage } from '../page-requests'
import { InventoryPage } from '../page-inventory'
import { FeedbackPage } from '../page-feedback'
import { MaintenancePage } from '../page-maintenance'
import { MyShiftsPage } from '../page-myshifts'
import { Overview } from '../overview'
import { StaffSchedule } from '../staff-schedule'
import type { Role } from './config'

const everyone: Role[] = ['front_desk', 'restaurant', 'housekeeping', 'maintenance', 'employee']

// Administrators see every page; other roles see the pages listing their role.
export const operationPages: { key: string; label: string; roles: Role[]; view: ComponentType }[] = [
  {key:'overview', label:'Overview', roles:[], view:Overview},
  {key:'staff', label:'Staff', roles:[], view:StaffSchedule},
  {key:'reservations', label:'Reservations', roles:['front_desk'], view:ReservationsPage},
  {key:'billing', label:'Billing and payments', roles:['front_desk'], view:RevenuePage},
  {key:'service-orders', label:'Service requests', roles:['front_desk'], view:ServiceRequestsPage},
  {key:'food-orders', label:'Food orders', roles:['restaurant'], view:FoodOrdersPage},
  {key:'guest-requests', label:'Guest requests', roles:['front_desk'], view:GuestRequestsPage},
  {key:'housekeeping', label:'Housekeeping', roles:['housekeeping'], view:HousekeepingPage},
  {key:'maintenance', label:'Maintenance', roles:everyone, view:MaintenancePage},
  {key:'my-schedule', label:'My shifts', roles:everyone, view:MyShiftsPage},
  {key:'inventory', label:'Inventory', roles:[], view:InventoryPage},
  {key:'feedback', label:'Guest feedback', roles:[], view:FeedbackPage},
  {key:'reports', label:'Reports', roles:[], view:AnalyticsPage},
]
