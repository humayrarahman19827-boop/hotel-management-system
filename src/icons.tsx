// Hugeicons (free set) exposed with a small, consistent props surface for the dashboard.
import type { CSSProperties } from 'react'
import { HugeiconsIcon } from '@hugeicons/react'
import {
  Add01Icon, Alert02Icon, ArrowDown01Icon, ArrowLeft01Icon, ArrowRight01Icon, BedDoubleIcon, Calendar03Icon, CheckmarkCircle02Icon, Clock01Icon,
  CleaningBucketIcon, CreditCardIcon, CustomerSupportIcon, File01Icon, HelpCircleIcon, Home01Icon, Invoice01Icon, Layers01Icon, Menu01Icon,
  Message01Icon, Notification01Icon, PackageIcon, Restaurant01Icon, Search01Icon, Settings01Icon, SidebarLeftIcon, StarIcon, Tag01Icon,
  UnfoldMoreIcon, UserGroupIcon, UserIcon, Wrench01Icon, FilterHorizontalIcon, RefreshIcon, Download01Icon, ArrowUpRight01Icon,
  ArrowReloadHorizontalIcon, TradeUpIcon, UserMultiple02Icon, BedSingle01Icon, Logout01Icon,
} from '@hugeicons/core-free-icons'

type Props = { size?: number; strokeWidth?: number; style?: CSSProperties; 'aria-hidden'?: boolean }
type Glyph = Parameters<typeof HugeiconsIcon>[0]['icon']
const make = (icon: Glyph) => ({ size = 18, strokeWidth = 1.6, style }: Props) =>
  <HugeiconsIcon icon={icon} size={size} strokeWidth={strokeWidth} style={style} aria-hidden="true" />

export const Filter = make(FilterHorizontalIcon)
export const Refresh = make(RefreshIcon)
export const Download = make(Download01Icon)
export const ArrowUpRight = make(ArrowUpRight01Icon)
export const Repeat = make(ArrowReloadHorizontalIcon)
export const TrendUp = make(TradeUpIcon)
export const People = make(UserMultiple02Icon)
export const Bed = make(BedSingle01Icon)
export const SignOut = make(Logout01Icon)
export const Plus = make(Add01Icon)
export const AlertTriangle = make(Alert02Icon)
export const ChevronDown = make(ArrowDown01Icon)
export const ChevronLeft = make(ArrowLeft01Icon)
export const ChevronRight = make(ArrowRight01Icon)
export const BedDouble = make(BedDoubleIcon)
export const CalendarDays = make(Calendar03Icon)
export const CheckCircle2 = make(CheckmarkCircle02Icon)
export const Clock = make(Clock01Icon)
export const SprayCan = make(CleaningBucketIcon)
export const CreditCard = make(CreditCardIcon)
export const ConciergeBell = make(CustomerSupportIcon)
export const FileText = make(File01Icon)
export const LifeBuoy = make(HelpCircleIcon)
export const Home = make(Home01Icon)
export const Receipt = make(Invoice01Icon)
export const Layers = make(Layers01Icon)
export const Menu = make(Menu01Icon)
export const MessageSquare = make(Message01Icon)
export const Bell = make(Notification01Icon)
export const Package = make(PackageIcon)
export const Utensils = make(Restaurant01Icon)
export const Search = make(Search01Icon)
export const Settings = make(Settings01Icon)
export const PanelLeftClose = make(SidebarLeftIcon)
export const Star = make(StarIcon)
export const Tag = make(Tag01Icon)
export const ChevronsUpDown = make(UnfoldMoreIcon)
export const Users = make(UserGroupIcon)
export const User = make(UserIcon)
export const Wrench = make(Wrench01Icon)
