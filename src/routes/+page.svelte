<script lang="ts">
  import { onMount } from 'svelte';
  import { appState } from '$lib/stores/appState';
  import MainMenu from '$lib/components/MainMenu.svelte';
  import HostSetup from '$lib/components/HostSetup.svelte';
  import ClientSetup from '$lib/components/ClientSetup.svelte';
  import ZeroTierJoin from '$lib/components/ZeroTierJoin.svelte';
  import NvidiaUpdates from '$lib/components/NvidiaUpdates.svelte';
  import FinalReport from '$lib/components/FinalReport.svelte';
  import Uninstall from '$lib/components/Uninstall.svelte';

  let currentView: string;
  let hasNvidiaGpu: boolean | null = null;
  let gpuName: string | null = null;
  let isWindows11: boolean | null = null;
  let isLoading = true;
  let initError: string | null = null;

  appState.subscribe(state => {
    currentView = state.currentView;
    hasNvidiaGpu = state.hasNvidiaGpu;
    gpuName = state.gpuName;
    isWindows11 = state.isWindows11;
  });

  onMount(async () => {
    try {
      const { invoke } = await import('@tauri-apps/api/tauri');

      // Check system info
      const systemInfo = await invoke<{ windows_build: number; is_windows_11: boolean; is_admin: boolean }>('get_system_info');

      // Check for NVIDIA GPU
      const gpuInfo = await invoke<{ name: string; is_nvidia: boolean } | null>('detect_nvidia_gpu');

      appState.update(state => ({
        ...state,
        isWindows11: systemInfo.is_windows_11,
        isAdmin: systemInfo.is_admin,
        hasNvidiaGpu: gpuInfo?.is_nvidia ?? false,
        gpuName: gpuInfo?.name ?? null
      }));

      if (!systemInfo.is_windows_11) {
        initError = `Este aplicativo requer Windows 11 (Build 22000+). Build atual: ${systemInfo.windows_build}`;
      }
    } catch (error) {
      console.error('Initialization error:', error);
      // In development mode without Tauri, use mock data
      appState.update(state => ({
        ...state,
        isWindows11: true,
        isAdmin: true,
        hasNvidiaGpu: true,
        gpuName: 'NVIDIA GeForce (Dev Mode)'
      }));
    } finally {
      isLoading = false;
    }
  });

  function goBack() {
    appState.update(state => ({ ...state, currentView: 'menu' }));
  }
</script>

<div class="app-container">
  <header class="app-header">
    <h1>Moonlight Setup</h1>
    {#if gpuName && currentView === 'menu'}
      <p class="gpu-info">
        <span class="status status-success">GPU: {gpuName}</span>
      </p>
    {/if}
  </header>

  <main class="app-content">
    {#if isLoading}
      <div class="loading-container">
        <div class="loading-spinner"></div>
        <p>Detectando sistema...</p>
      </div>
    {:else if initError}
      <div class="error-container">
        <span class="icon icon-error"></span>
        <p>{initError}</p>
      </div>
    {:else}
      {#if currentView === 'menu'}
        <MainMenu />
      {:else if currentView === 'host-setup'}
        <HostSetup on:back={goBack} />
      {:else if currentView === 'client-setup'}
        <ClientSetup on:back={goBack} />
      {:else if currentView === 'zerotier'}
        <ZeroTierJoin on:back={goBack} />
      {:else if currentView === 'nvidia-updates'}
        <NvidiaUpdates on:back={goBack} />
      {:else if currentView === 'uninstall'}
        <Uninstall on:back={goBack} />
      {:else if currentView === 'report'}
        <FinalReport on:back={goBack} />
      {/if}
    {/if}
  </main>

  <footer class="app-footer">
    <p class="version">v1.0.0</p>
  </footer>
</div>

<style>
  .loading-container {
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    height: 100%;
    gap: 1rem;
  }

  .loading-spinner {
    width: 48px;
    height: 48px;
    border: 3px solid var(--border-subtle);
    border-top-color: var(--accent-green);
    border-radius: 50%;
    animation: spin 1s linear infinite;
  }

  @keyframes spin {
    to { transform: rotate(360deg); }
  }

  .error-container {
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    height: 100%;
    gap: 1rem;
    color: var(--accent-red);
  }

  .gpu-info {
    margin-top: var(--spacing-sm);
  }

  .version {
    font-size: 0.75rem;
    color: var(--text-muted);
  }
</style>
