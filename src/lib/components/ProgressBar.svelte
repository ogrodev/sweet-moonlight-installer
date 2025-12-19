<script lang="ts">
  export let name: string;
  export let progress: number = 0;
  export let downloaded: number = 0;
  export let total: number = 0;
  export let speed: number = 0;

  function formatBytes(bytes: number): string {
    if (bytes === 0) return '0 B';
    const k = 1024;
    const sizes = ['B', 'KB', 'MB', 'GB'];
    const i = Math.floor(Math.log(bytes) / Math.log(k));
    return parseFloat((bytes / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i];
  }

  function formatSpeed(bytesPerSecond: number): string {
    return formatBytes(bytesPerSecond) + '/s';
  }
</script>

<div class="progress-container">
  <div class="progress-header">
    <span class="name">{name}</span>
    <span class="stats">
      {#if total > 0}
        {formatBytes(downloaded)} / {formatBytes(total)}
        {#if speed > 0}
          <span class="speed">({formatSpeed(speed)})</span>
        {/if}
      {:else}
        Preparando...
      {/if}
    </span>
  </div>
  <div class="progress-bar">
    <div class="progress-fill" style="width: {progress}%"></div>
  </div>
  <div class="progress-footer">
    <span class="percentage">{progress.toFixed(1)}%</span>
  </div>
</div>

<style>
  .progress-container {
    background: var(--bg-secondary);
    border: 1px solid var(--border-subtle);
    border-radius: var(--radius-md);
    padding: var(--spacing-md);
  }

  .progress-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: var(--spacing-sm);
  }

  .name {
    font-weight: 600;
    color: var(--text-primary);
  }

  .stats {
    font-size: 0.85rem;
    color: var(--text-secondary);
    font-family: 'Consolas', monospace;
  }

  .speed {
    color: var(--accent-cyan);
  }

  .progress-bar {
    height: 8px;
    background: rgba(255, 255, 255, 0.1);
    border-radius: var(--radius-sm);
    overflow: hidden;
  }

  .progress-fill {
    height: 100%;
    background: linear-gradient(90deg, var(--accent-green) 0%, var(--accent-cyan) 100%);
    border-radius: var(--radius-sm);
    transition: width 0.3s ease;
  }

  .progress-footer {
    display: flex;
    justify-content: flex-end;
    margin-top: var(--spacing-xs);
  }

  .percentage {
    font-size: 0.85rem;
    font-weight: 600;
    color: var(--accent-green);
    font-family: 'Consolas', monospace;
  }
</style>
