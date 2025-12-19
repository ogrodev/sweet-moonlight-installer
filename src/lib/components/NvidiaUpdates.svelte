<script lang="ts">
  import { createEventDispatcher } from 'svelte';

  const dispatch = createEventDispatcher();

  type Phase = 'confirm' | 'processing' | 'complete' | 'error';

  let phase: Phase = 'confirm';
  let blockedPath: string | null = null;
  let error: string | null = null;

  async function disableUpdates() {
    phase = 'processing';

    try {
      const { invoke } = await import('@tauri-apps/api/tauri');
      blockedPath = await invoke<string>('disable_nvidia_updates');
      phase = 'complete';
    } catch (err) {
      error = String(err);
      phase = 'error';
    }
  }
</script>

<div class="nvidia-container animate-slide-in">
  <div class="header">
    <button class="back-btn" on:click={() => dispatch('back')}>
      ← Voltar
    </button>
    <h2>Desativar Atualizacoes NVIDIA</h2>
  </div>

  {#if phase === 'confirm'}
    <div class="content">
      <div class="info-box">
        <span class="icon">i</span>
        <div>
          <strong>O que isso faz?</strong>
          <p>
            Esta opcao bloqueia as atualizacoes automaticas do GeForce Experience,
            criando um arquivo de bloqueio em modo somente-leitura.
          </p>
          <p class="path">
            Arquivo: <code>%ProgramData%\NVIDIA Corporation\Downloader\gfeupdate.json</code>
          </p>
        </div>
      </div>

      <div class="warning-box">
        <span class="icon">!</span>
        <div>
          <strong>Aviso</strong>
          <p>
            Ao desativar atualizacoes, voce nao recebera correcoes de bugs ou novos recursos
            automaticamente. Recomendado apenas se as atualizacoes estiverem causando problemas.
          </p>
        </div>
      </div>

      <div class="actions">
        <button class="btn btn-secondary" on:click={() => dispatch('back')}>
          Cancelar
        </button>
        <button class="btn btn-primary" on:click={disableUpdates}>
          Desativar Atualizacoes
        </button>
      </div>
    </div>

  {:else if phase === 'processing'}
    <div class="content center">
      <div class="loading-spinner"></div>
      <p>Bloqueando atualizacoes...</p>
    </div>

  {:else if phase === 'complete'}
    <div class="content">
      <div class="success-box">
        <span class="icon">✓</span>
        <div>
          <strong>Atualizacoes desativadas com sucesso!</strong>
          <p>Arquivo bloqueado:</p>
          <code>{blockedPath}</code>
          <p class="note">Status: Somente-leitura</p>
        </div>
      </div>

      <button class="btn btn-primary" on:click={() => dispatch('back')}>
        Voltar ao Menu
      </button>
    </div>

  {:else if phase === 'error'}
    <div class="content">
      <div class="error-box">
        <span class="icon">✗</span>
        <div>
          <strong>Erro ao desativar atualizacoes</strong>
          <p>{error}</p>
        </div>
      </div>

      <div class="actions">
        <button class="btn btn-secondary" on:click={() => dispatch('back')}>
          Voltar
        </button>
        <button class="btn btn-primary" on:click={() => { phase = 'confirm'; error = null; }}>
          Tentar Novamente
        </button>
      </div>
    </div>
  {/if}
</div>

<style>
  .nvidia-container {
    max-width: 550px;
    margin: 0 auto;
  }

  .header {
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
  }

  .back-btn:hover {
    color: var(--accent-cyan);
  }

  .content {
    display: flex;
    flex-direction: column;
    gap: var(--spacing-lg);
  }

  .content.center {
    align-items: center;
    justify-content: center;
    min-height: 200px;
  }

  .info-box, .warning-box, .success-box, .error-box {
    display: flex;
    gap: var(--spacing-md);
    padding: var(--spacing-md);
    border-radius: var(--radius-md);
  }

  .info-box {
    background: rgba(0, 255, 200, 0.1);
    border: 1px solid var(--accent-cyan);
  }

  .info-box .icon {
    color: var(--accent-cyan);
    font-size: 1.5rem;
    font-weight: bold;
  }

  .warning-box {
    background: rgba(255, 204, 0, 0.1);
    border: 1px solid var(--accent-yellow);
  }

  .warning-box .icon {
    color: var(--accent-yellow);
    font-size: 1.5rem;
  }

  .success-box {
    background: rgba(118, 185, 0, 0.1);
    border: 1px solid var(--accent-green);
  }

  .success-box .icon {
    color: var(--accent-green);
    font-size: 1.5rem;
  }

  .error-box {
    background: rgba(255, 68, 68, 0.1);
    border: 1px solid var(--accent-red);
  }

  .error-box .icon {
    color: var(--accent-red);
    font-size: 1.5rem;
  }

  .path {
    margin-top: var(--spacing-sm);
  }

  code {
    display: block;
    background: var(--bg-secondary);
    padding: var(--spacing-sm);
    border-radius: var(--radius-sm);
    font-family: 'Consolas', monospace;
    font-size: 0.85rem;
    word-break: break-all;
    margin-top: var(--spacing-xs);
  }

  .note {
    font-size: 0.85rem;
    color: var(--accent-green);
    margin-top: var(--spacing-sm);
  }

  .actions {
    display: flex;
    gap: var(--spacing-md);
    justify-content: flex-end;
  }

  .loading-spinner {
    width: 48px;
    height: 48px;
    border: 3px solid var(--border-subtle);
    border-top-color: var(--accent-magenta);
    border-radius: 50%;
    animation: spin 1s linear infinite;
  }

  @keyframes spin {
    to { transform: rotate(360deg); }
  }
</style>
