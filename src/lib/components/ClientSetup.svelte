<script lang="ts">
  import { createEventDispatcher } from 'svelte';
  import { appState } from '$lib/stores/appState';
  import ZeroTierInput from './ZeroTierInput.svelte';
  import ProgressBar from './ProgressBar.svelte';
  import StatusBadge from './StatusBadge.svelte';

  const dispatch = createEventDispatcher();

  type SetupPhase = 'zerotier-input' | 'checking' | 'downloading' | 'installing' | 'configuring' | 'complete';

  let phase: SetupPhase = 'zerotier-input';
  let networkId = '';
  let installers = {
    'ZeroTier': { status: 'pending' as const, progress: 0, downloaded: 0, total: 0, speed: 0, skip: false, error: undefined as string | undefined },
    'Moonlight': { status: 'pending' as const, progress: 0, downloaded: 0, total: 0, speed: 0, skip: false, error: undefined as string | undefined },
  };

  const INSTALLER_URLS = {
    'ZeroTier': 'https://download.zerotier.com/RELEASES/1.14.2/dist/ZeroTier%20One.msi',
    'Moonlight': 'https://github.com/moonlight-stream/moonlight-qt/releases/download/v6.1.0/MoonlightSetup-6.1.0.exe',
  };

  const INSTALL_PATHS = {
    'ZeroTier': 'C:\\Program Files (x86)\\ZeroTier\\One\\zerotier-one_x64.exe',
    'Moonlight': 'C:\\Program Files\\Moonlight Game Streaming Project\\Moonlight.exe',
  };

  async function handleNetworkIdSubmit(event: CustomEvent<string>) {
    networkId = event.detail;
    appState.setZeroTierInfo(networkId);
    phase = 'checking';
    await checkExistingInstallations();
  }

  async function checkExistingInstallations() {
    try {
      const { invoke } = await import('@tauri-apps/api/tauri');

      for (const [name, path] of Object.entries(INSTALL_PATHS)) {
        const exists = await invoke<boolean>('check_existing_installation', { executablePath: path });
        if (exists) {
          installers[name as keyof typeof installers].skip = true;
          installers[name as keyof typeof installers].status = 'skipped';
        }
      }
    } catch (error) {
      console.error('Error checking installations:', error);
    }

    phase = 'downloading';
    await startDownloads();
  }

  async function startDownloads() {
    const { invoke } = await import('@tauri-apps/api/tauri');
    const { listen } = await import('@tauri-apps/api/event');

    const unlisten = await listen<{ name: string; downloaded: number; total: number; percentage: number; speed_mbps: number }>('download_progress', (event) => {
      const { name, downloaded, total, percentage, speed_mbps } = event.payload;
      if (installers[name as keyof typeof installers]) {
        installers[name as keyof typeof installers].progress = percentage;
        installers[name as keyof typeof installers].downloaded = downloaded;
        installers[name as keyof typeof installers].total = total;
        installers[name as keyof typeof installers].speed = speed_mbps * 1024 * 1024;
        installers = installers;
      }
    });

    try {
      for (const [name, url] of Object.entries(INSTALLER_URLS)) {
        const installer = installers[name as keyof typeof installers];
        if (installer.skip) continue;

        installer.status = 'downloading';
        installers = installers;

        const filename = url.split('/').pop()!.replace(/%20/g, ' ');
        const destPath = `${await invoke<string>('get_temp_path')}\\MoonlightSetup\\${filename}`;

        try {
          await invoke('download_installer', { name, url, destPath });
          installer.status = 'pending';
          installer.progress = 100;
        } catch (error) {
          installer.status = 'failed';
          installer.error = String(error);
          appState.addError(`Download ${name}: ${error}`);
        }

        installers = installers;
      }
    } finally {
      unlisten();
    }

    phase = 'installing';
    await startInstallations();
  }

  async function startInstallations() {
    const { invoke } = await import('@tauri-apps/api/tauri');

    const installArgs: Record<string, string[]> = {
      'ZeroTier': ['/quiet', '/norestart'],
      'Moonlight': ['/S'],
    };

    for (const [name, url] of Object.entries(INSTALLER_URLS)) {
      const installer = installers[name as keyof typeof installers];
      if (installer.skip || installer.status === 'failed') continue;

      installer.status = 'installing';
      installers = installers;

      const filename = url.split('/').pop()!.replace(/%20/g, ' ');
      const installerPath = `${await invoke<string>('get_temp_path')}\\MoonlightSetup\\${filename}`;

      try {
        const result = await invoke<{ success: boolean; exit_code: number; error_message: string | null }>('install_software', {
          name,
          installerPath,
          arguments: installArgs[name] || [],
        });

        if (result.success) {
          installer.status = 'completed';
        } else {
          installer.status = 'failed';
          installer.error = result.error_message || `Codigo de saida: ${result.exit_code}`;
          appState.addError(`Instalacao ${name}: ${installer.error}`);
        }
      } catch (error) {
        installer.status = 'failed';
        installer.error = String(error);
        appState.addError(`Instalacao ${name}: ${error}`);
      }

      installers = installers;
    }

    phase = 'configuring';
    await configureServices();
  }

  async function configureServices() {
    const { invoke } = await import('@tauri-apps/api/tauri');

    try {
      // Join ZeroTier network
      const cliPath = await invoke<string | null>('find_zerotier_cli');
      if (cliPath) {
        const result = await invoke<{ success: boolean; device_id: string | null; message: string }>('join_zerotier_network', {
          cliPath,
          networkId,
        });

        if (result.device_id) {
          appState.setZeroTierInfo(networkId, result.device_id);
        }
      }

      // Launch Moonlight
      await invoke('launch_application', {
        path: 'C:\\Program Files\\Moonlight Game Streaming Project\\Moonlight.exe'
      });

    } catch (error) {
      console.error('Configuration error:', error);
      appState.addError(`Configuracao: ${error}`);
    }

    phase = 'complete';
    appState.setView('report');
  }
</script>

<div class="setup-container animate-slide-in">
  <div class="setup-header">
    <button class="back-btn" on:click={() => dispatch('back')} disabled={phase !== 'zerotier-input'}>
      ← Voltar
    </button>
    <h2>Configuracao CLIENT</h2>
  </div>

  {#if phase === 'zerotier-input'}
    <div class="phase-content">
      <p class="phase-description">
        Informe o Network ID da rede ZeroTier que voce deseja conectar.
      </p>
      <ZeroTierInput on:submit={handleNetworkIdSubmit} />
    </div>

  {:else if phase === 'checking'}
    <div class="phase-content center">
      <div class="loading-spinner"></div>
      <p>Verificando instalacoes existentes...</p>
    </div>

  {:else if phase === 'downloading' || phase === 'installing'}
    <div class="phase-content">
      <h3>{phase === 'downloading' ? 'Baixando Instaladores' : 'Instalando Software'}</h3>

      <div class="installers-list">
        {#each Object.entries(installers) as [name, info]}
          {#if info.status === 'downloading'}
            <ProgressBar
              {name}
              progress={info.progress}
              downloaded={info.downloaded}
              total={info.total}
              speed={info.speed}
            />
          {:else}
            <StatusBadge {name} status={info.status} error={info.error} />
          {/if}
        {/each}
      </div>
    </div>

  {:else if phase === 'configuring'}
    <div class="phase-content center">
      <div class="loading-spinner"></div>
      <p>Configurando servicos...</p>
    </div>
  {/if}
</div>

<style>
  .setup-container {
    max-width: 600px;
    margin: 0 auto;
  }

  .setup-header {
    display: flex;
    align-items: center;
    gap: var(--spacing-md);
    margin-bottom: var(--spacing-lg);
  }

  .back-btn {
    background: none;
    border: none;
    color: var(--text-secondary);
    cursor: pointer;
    font-size: 1rem;
    padding: var(--spacing-sm);
    transition: color 0.2s;
  }

  .back-btn:hover:not(:disabled) {
    color: var(--accent-cyan);
  }

  .back-btn:disabled {
    opacity: 0.5;
    cursor: not-allowed;
  }

  .phase-content {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-lg);
  }

  .phase-content.center {
    align-items: center;
    justify-content: center;
    min-height: 200px;
  }

  .phase-description {
    color: var(--text-secondary);
    line-height: 1.6;
  }

  h3 {
    color: var(--accent-cyan);
    font-size: 1rem;
    text-transform: uppercase;
    letter-spacing: 1px;
  }

  .installers-list {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-md);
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
</style>
