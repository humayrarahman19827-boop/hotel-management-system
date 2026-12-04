import { configureStore, createSlice, type PayloadAction } from '@reduxjs/toolkit'
import { useDispatch, useSelector } from 'react-redux'
import type { Profile } from './api'

const accounts = createSlice({
  name: 'account',
  initialState: { profile: null as Profile | null, ready: false },
  reducers: {
    setProfile(state, action: PayloadAction<Profile | null>) {
      state.profile = action.payload
      state.ready = true
    },
  },
})

export const { setProfile } = accounts.actions
export const store = configureStore({ reducer: { account: accounts.reducer } })
export const useAppSelector = useSelector.withTypes<ReturnType<typeof store.getState>>()
export const useAppDispatch = useDispatch.withTypes<typeof store.dispatch>()