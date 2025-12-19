import { writable, derived } from 'svelte/store';

export type AppView = 'menu' | 'host-setup' | 'client-setup' | 'zerotier' | 'nvidia-updates' | 'report';
export type InstallStatus = 'pending' | 'downloading' | 'installing' | 'completed' | 'failed' | 'skipped';

export interface InstallerInfo {
  name: string;
  status: InstallStatus;
  progress: number;
  downloaded: number;
  total: number;
  speed: number;
  error?: string;
}

export interface AppState {
  currentView: AppView;
  hasNvidiaGpu: boolean | null;
  gpuName: string | null;
  isWindows11: boolean | null;
  isAdmin: boolean;
  zeroTierNetworkId: string;
  zeroTierDeviceId: string | null;
  installers: Record<string, InstallerInfo>;
  errors: string[];
  isHost: boolean;
}

const initialState: AppState = {
  currentView: 'menu',
  hasNvidiaGpu: null,
  gpuName: null,
  isWindows11: null,
  isAdmin: false,
  zeroTierNetworkId: '',
  zeroTierDeviceId: null,
  installers: {},
  errors: [],
  isHost: false,
};

function createAppState() {
  const { subscribe, set, update } = writable<AppState>(initialState);

  return {
    subscribe,
    set,
    update,
    reset: () => set(initialState),

    setView: (view: AppView) => update(state => ({ ...state, currentView: view })),

    setInstaller: (name: string, info: Partial<InstallerInfo>) => update(state => ({
      ...state,
      installers: {
        ...state.installers,
        [name]: { ...state.installers[name], ...info } as InstallerInfo
      }
    })),

    addError: (error: string) => update(state => ({
      ...state,
      errors: [...state.errors, error]
    })),

    clearErrors: () => update(state => ({ ...state, errors: [] })),

    setZeroTierInfo: (networkId: string, deviceId?: string) => update(state => ({
      ...state,
      zeroTierNetworkId: networkId,
      zeroTierDeviceId: deviceId ?? state.zeroTierDeviceId
    }))
  };
}

export const appState = createAppState();

// Derived stores
export const canBeHost = derived(appState, $state => $state.hasNvidiaGpu === true);
export const hasErrors = derived(appState, $state => $state.errors.length > 0);
export const allInstallersComplete = derived(appState, $state => {
  const installers = Object.values($state.installers);
  if (installers.length === 0) return false;
  return installers.every(i => i.status === 'completed' || i.status === 'skipped');
});
