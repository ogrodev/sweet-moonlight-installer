<script lang="ts">
  export let status: 'pending' | 'downloading' | 'installing' | 'completed' | 'failed' | 'skipped' | 'uninstalling' | 'uninstalled';
  export let name: string;
  export let error: string | undefined = undefined;

  const statusConfig: Record<string, { label: string; icon: string; class: string; isSpinner?: boolean }> = {
    pending: { label: 'Pendente', icon: '○', class: 'status-pending' },
    downloading: { label: 'Baixando...', icon: '↓', class: 'status-info' },
    installing: { label: 'Instalando...', icon: '', class: 'status-warning', isSpinner: true },
    completed: { label: 'Instalado', icon: '✓', class: 'status-success' },
    failed: { label: 'Falhou', icon: '✗', class: 'status-error' },
    skipped: { label: 'Pulado', icon: '→', class: 'status-pending' },
    uninstalling: { label: 'Desinstalando...', icon: '', class: 'status-warning', isSpinner: true },
    uninstalled: { label: 'Desinstalado', icon: '✓', class: 'status-success' },
  };

  $: config = statusConfig[status];
</script>

<div class="status-row">
  <div class="status-info">
    {#if config.isSpinner}
      <span class="spinner"></span>
    {:else}
      <span class="status-icon {config.class}">{config.icon}</span>
    {/if}
    <span class="status-name">{name}</span>
  </div>
  <div class="status-badge-container">
    <span class="status {config.class}">{config.label}</span>
  </div>
  {#if error}
    <div class="error-message">{error}</div>
  {/if}
</div>

<style>
  .status-row {
    display: flex;
    align-items: center;
    justify-content: space-between;
    flex-wrap: wrap;
    gap: var(--spacing-sm);
    padding: var(--spacing-sm) var(--spacing-md);
    background: var(--bg-secondary);
    border: 1px solid var(--border-subtle);
    border-radius: var(--radius-md);
  }

  .status-info {
    display: flex;
    align-items: center;
    gap: var(--spacing-sm);
  }

  .status-icon {
    font-size: 1.2rem;
    width: 24px;
    text-align: center;
  }

  .status-icon.status-info {
    animation: bounce 1s ease infinite;
  }

  .spinner {
    width: 18px;
    height: 18px;
    border: 2px solid var(--border-subtle);
    border-top-color: var(--accent-yellow);
    border-radius: 50%;
    animation: spin 0.8s linear infinite;
    flex-shrink: 0;
  }

  @keyframes bounce {
    0%, 100% { transform: translateY(0); }
    50% { transform: translateY(-4px); }
  }

  @keyframes spin {
    to { transform: rotate(360deg); }
  }

  .status-name {
    font-weight: 500;
    color: var(--text-primary);
  }

  .error-message {
    width: 100%;
    font-size: 0.85rem;
    color: var(--accent-red);
    margin-top: var(--spacing-xs);
    padding-left: 32px;
  }
</style>
