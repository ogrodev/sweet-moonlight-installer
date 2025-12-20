use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;
use std::process::Command;
use tauri::Window;

#[cfg(windows)]
use std::os::windows::process::CommandExt;
#[cfg(windows)]
use wmi::{COMLibrary, Variant, WMIConnection};
#[cfg(windows)]
use winreg::enums::*;
#[cfg(windows)]
use winreg::RegKey;

#[cfg(windows)]
const CREATE_NO_WINDOW: u32 = 0x08000000;

// ============================================================================
// DATA STRUCTURES
// ============================================================================

#[derive(Serialize, Deserialize)]
pub struct SystemInfo {
    pub windows_build: u32,
    pub is_windows_11: bool,
    pub is_admin: bool,
}

#[derive(Serialize, Deserialize)]
pub struct GpuInfo {
    pub name: String,
    pub is_nvidia: bool,
}

#[derive(Clone, Serialize)]
pub struct DownloadProgress {
    pub name: String,
    pub downloaded: u64,
    pub total: u64,
    pub percentage: f32,
    pub speed_mbps: f32,
}

#[derive(Serialize, Deserialize)]
pub struct InstallResult {
    pub success: bool,
    pub exit_code: i32,
    pub error_message: Option<String>,
}

#[derive(Serialize, Deserialize)]
pub struct JoinResult {
    pub success: bool,
    pub device_id: Option<String>,
    pub message: String,
}

// ============================================================================
// SYSTEM INFO COMMANDS
// ============================================================================

#[tauri::command]
pub fn get_system_info() -> Result<SystemInfo, String> {
    #[cfg(windows)]
    {
        let hklm = RegKey::predef(HKEY_LOCAL_MACHINE);
        let nt_key = hklm
            .open_subkey(r"SOFTWARE\Microsoft\Windows NT\CurrentVersion")
            .map_err(|e| e.to_string())?;

        let build_str: String = nt_key
            .get_value("CurrentBuild")
            .unwrap_or_else(|_| "0".to_string());

        let build: u32 = build_str.parse().unwrap_or(0);

        Ok(SystemInfo {
            windows_build: build,
            is_windows_11: build >= 22000,
            is_admin: is_elevated(),
        })
    }

    #[cfg(not(windows))]
    {
        Ok(SystemInfo {
            windows_build: 0,
            is_windows_11: false,
            is_admin: false,
        })
    }
}

#[cfg(windows)]
fn is_elevated() -> bool {
    Command::new("net")
        .args(["session"])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map(|o| o.status.success())
        .unwrap_or(false)
}

#[cfg(not(windows))]
fn is_elevated() -> bool {
    false
}

// ============================================================================
// GPU DETECTION
// ============================================================================

#[tauri::command]
pub fn detect_nvidia_gpu() -> Result<Option<GpuInfo>, String> {
    #[cfg(windows)]
    {
        let com_con = COMLibrary::new().map_err(|e| e.to_string())?;
        let wmi_con = WMIConnection::new(com_con).map_err(|e| e.to_string())?;

        let results: Vec<HashMap<String, Variant>> = wmi_con
            .raw_query("SELECT Name FROM Win32_VideoController")
            .map_err(|e| e.to_string())?;

        for gpu in results {
            if let Some(Variant::String(name)) = gpu.get("Name") {
                if name.to_uppercase().contains("NVIDIA") {
                    return Ok(Some(GpuInfo {
                        name: name.clone(),
                        is_nvidia: true,
                    }));
                }
            }
        }

        Ok(None)
    }

    #[cfg(not(windows))]
    {
        Ok(None)
    }
}

// ============================================================================
// FILE SYSTEM COMMANDS
// ============================================================================

#[tauri::command]
pub fn check_existing_installation(executable_path: String) -> bool {
    std::path::Path::new(&executable_path).exists()
}

#[tauri::command]
pub fn get_temp_path() -> String {
    std::env::temp_dir().to_string_lossy().to_string()
}

// ============================================================================
// DOWNLOAD COMMANDS
// ============================================================================

#[tauri::command]
pub async fn download_installer(
    window: Window,
    name: String,
    url: String,
    dest_path: String,
) -> Result<String, String> {
    // Create parent directory if needed
    let path = PathBuf::from(&dest_path);
    if let Some(parent) = path.parent() {
        tokio::fs::create_dir_all(parent)
            .await
            .map_err(|e| e.to_string())?;
    }

    let client = reqwest::Client::builder()
        .timeout(std::time::Duration::from_secs(300))
        .build()
        .map_err(|e| e.to_string())?;

    let mut attempts = 0;
    const MAX_ATTEMPTS: u32 = 3;

    while attempts < MAX_ATTEMPTS {
        attempts += 1;

        match download_with_progress(&client, &window, &name, &url, &dest_path).await {
            Ok(_) => {
                // Validate downloaded file
                if validate_download(&dest_path).await? {
                    return Ok(dest_path);
                }
                // Invalid file, retry
                tokio::fs::remove_file(&dest_path).await.ok();
            }
            Err(e) if attempts < MAX_ATTEMPTS => {
                window
                    .emit("download_retry", (&name, attempts))
                    .ok();
                tokio::time::sleep(std::time::Duration::from_secs(5)).await;
            }
            Err(e) => return Err(e),
        }
    }

    Err(format!("Falha apos {} tentativas", MAX_ATTEMPTS))
}

async fn download_with_progress(
    client: &reqwest::Client,
    window: &Window,
    name: &str,
    url: &str,
    dest_path: &str,
) -> Result<(), String> {
    use futures_util::StreamExt;
    use tokio::fs::File;
    use tokio::io::AsyncWriteExt;

    let response = client.get(url).send().await.map_err(|e| e.to_string())?;

    if !response.status().is_success() {
        return Err(format!("HTTP error: {}", response.status()));
    }

    let total = response.content_length().unwrap_or(0);

    let mut file = File::create(dest_path).await.map_err(|e| e.to_string())?;
    let mut stream = response.bytes_stream();
    let mut downloaded: u64 = 0;
    let start_time = std::time::Instant::now();

    while let Some(chunk) = stream.next().await {
        let chunk = chunk.map_err(|e| e.to_string())?;
        file.write_all(&chunk).await.map_err(|e| e.to_string())?;
        downloaded += chunk.len() as u64;

        let elapsed = start_time.elapsed().as_secs_f32();
        let speed_mbps = if elapsed > 0.0 {
            (downloaded as f32 / 1_048_576.0) / elapsed
        } else {
            0.0
        };

        window
            .emit(
                "download_progress",
                DownloadProgress {
                    name: name.to_string(),
                    downloaded,
                    total,
                    percentage: if total > 0 {
                        (downloaded as f32 / total as f32) * 100.0
                    } else {
                        0.0
                    },
                    speed_mbps,
                },
            )
            .ok();
    }

    file.flush().await.map_err(|e| e.to_string())?;
    Ok(())
}

async fn validate_download(path: &str) -> Result<bool, String> {
    use tokio::io::AsyncReadExt;

    let metadata = tokio::fs::metadata(path).await.map_err(|e| e.to_string())?;

    // Check minimum file size (1KB)
    if metadata.len() < 1024 {
        return Ok(false);
    }

    // Validate MSI magic bytes
    if path.to_lowercase().ends_with(".msi") {
        let mut file = tokio::fs::File::open(path)
            .await
            .map_err(|e| e.to_string())?;
        let mut magic = [0u8; 4];
        file.read_exact(&mut magic)
            .await
            .map_err(|e| e.to_string())?;

        // MSI magic: D0 CF 11 E0
        if magic != [0xD0, 0xCF, 0x11, 0xE0] {
            return Ok(false);
        }
    }

    Ok(true)
}

// ============================================================================
// INSTALLATION COMMANDS
// ============================================================================

#[tauri::command]
pub fn install_software(
    _name: String,
    installer_path: String,
    arguments: Vec<String>,
) -> Result<InstallResult, String> {
    let path = std::path::Path::new(&installer_path);

    if !path.exists() {
        return Err(format!("Instalador nao encontrado: {}", installer_path));
    }

    let (program, args) = if installer_path.to_lowercase().ends_with(".msi") {
        let mut msi_args = vec!["/i".to_string(), installer_path.clone()];
        msi_args.extend(arguments);
        ("msiexec.exe".to_string(), msi_args)
    } else {
        (installer_path.clone(), arguments)
    };

    #[cfg(windows)]
    let output = Command::new(&program)
        .args(&args)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| format!("Falha ao executar instalador: {}", e))?;

    #[cfg(not(windows))]
    let output = Command::new(&program)
        .args(&args)
        .output()
        .map_err(|e| format!("Falha ao executar instalador: {}", e))?;

    let exit_code = output.status.code().unwrap_or(-1);
    let success = exit_code == 0 || exit_code == 3010; // 3010 = reboot required

    let error_message = if !success {
        Some(match exit_code {
            1603 => "Erro fatal durante instalacao".to_string(),
            1619 => "Pacote de instalacao nao pode ser aberto".to_string(),
            1620 => "Pacote de instalacao invalido".to_string(),
            1633 => "Plataforma incompativel".to_string(),
            _ => format!("Codigo de erro: {}", exit_code),
        })
    } else {
        None
    };

    Ok(InstallResult {
        success,
        exit_code,
        error_message,
    })
}

// ============================================================================
// ZEROTIER COMMANDS
// ============================================================================

const ZEROTIER_CLI_PATHS: &[&str] = &[
    r"C:\Program Files (x86)\ZeroTier\One\zerotier-cli.bat",
    r"C:\ProgramData\ZeroTier\One\zerotier-cli.bat",
    r"C:\Program Files\ZeroTier\One\zerotier-cli.bat",
    r"C:\Program Files (x86)\ZeroTier\One\zerotier-cli_x64.exe",
    r"C:\ProgramData\ZeroTier\One\zerotier-cli_x64.exe",
    r"C:\Program Files\ZeroTier\One\zerotier-cli_x64.exe",
];

#[tauri::command]
pub fn find_zerotier_cli() -> Option<String> {
    for path in ZEROTIER_CLI_PATHS {
        if std::path::Path::new(path).exists() {
            return Some(path.to_string());
        }
    }
    None
}

#[tauri::command]
pub fn join_zerotier_network(cli_path: String, network_id: String) -> Result<JoinResult, String> {
    // Validate network ID format (16 hex characters)
    if !network_id.chars().all(|c| c.is_ascii_hexdigit()) || network_id.len() != 16 {
        return Err("Network ID invalido. Deve ter 16 caracteres hexadecimais.".to_string());
    }

    #[cfg(windows)]
    {
        // Start service if needed (silent)
        Command::new("net")
            .args(["start", "ZeroTierOneService"])
            .creation_flags(CREATE_NO_WINDOW)
            .output()
            .ok();
    }

    #[cfg(not(windows))]
    {
        Command::new("net")
            .args(["start", "ZeroTierOneService"])
            .output()
            .ok();
    }

    std::thread::sleep(std::time::Duration::from_secs(2));

    // Join network
    #[cfg(windows)]
    let join_output = Command::new(&cli_path)
        .args(["join", &network_id])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;

    #[cfg(not(windows))]
    let join_output = Command::new(&cli_path)
        .args(["join", &network_id])
        .output()
        .map_err(|e| e.to_string())?;

    let join_message = String::from_utf8_lossy(&join_output.stdout).to_string();

    std::thread::sleep(std::time::Duration::from_secs(3));

    // Verify join
    #[cfg(windows)]
    let verify_output = Command::new(&cli_path)
        .args(["listnetworks"])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| e.to_string())?;

    #[cfg(not(windows))]
    let verify_output = Command::new(&cli_path)
        .args(["listnetworks"])
        .output()
        .map_err(|e| e.to_string())?;

    let networks = String::from_utf8_lossy(&verify_output.stdout).to_lowercase();
    let joined = networks.contains(&network_id.to_lowercase());

    // Get device ID
    #[cfg(windows)]
    let device_id = Command::new(&cli_path)
        .args(["info"])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .ok()
        .and_then(|o| {
            let info = String::from_utf8_lossy(&o.stdout);
            info.split_whitespace()
                .find(|s| s.len() == 10 && s.chars().all(|c| c.is_ascii_hexdigit()))
                .map(|s| s.to_string())
        });

    #[cfg(not(windows))]
    let device_id = Command::new(&cli_path)
        .args(["info"])
        .output()
        .ok()
        .and_then(|o| {
            let info = String::from_utf8_lossy(&o.stdout);
            info.split_whitespace()
                .find(|s| s.len() == 10 && s.chars().all(|c| c.is_ascii_hexdigit()))
                .map(|s| s.to_string())
        });

    Ok(JoinResult {
        success: joined,
        device_id,
        message: join_message,
    })
}

// ============================================================================
// NVIDIA COMMANDS
// ============================================================================

#[tauri::command]
pub fn disable_nvidia_updates() -> Result<String, String> {
    let path = PathBuf::from(r"C:\ProgramData\NVIDIA Corporation\Downloader\gfeupdate.json");

    // Create directory if needed
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent).map_err(|e| e.to_string())?;
    }

    // Remove read-only if exists
    if path.exists() {
        let mut perms = fs::metadata(&path).map_err(|e| e.to_string())?.permissions();
        perms.set_readonly(false);
        fs::set_permissions(&path, perms).map_err(|e| e.to_string())?;
    }

    // Write empty content
    fs::write(&path, "").map_err(|e| e.to_string())?;

    // Set read-only
    let mut perms = fs::metadata(&path).map_err(|e| e.to_string())?.permissions();
    perms.set_readonly(true);
    fs::set_permissions(&path, perms).map_err(|e| e.to_string())?;

    Ok(path.to_string_lossy().to_string())
}

// ============================================================================
// APPLICATION LAUNCH
// ============================================================================

#[tauri::command]
pub fn launch_application(path: String) -> Result<(), String> {
    if !std::path::Path::new(&path).exists() {
        return Err(format!("Aplicativo nao encontrado: {}", path));
    }

    #[cfg(windows)]
    {
        Command::new("cmd")
            .args(["/C", "start", "", &path])
            .spawn()
            .map_err(|e| e.to_string())?;
    }

    #[cfg(not(windows))]
    {
        Command::new("open")
            .arg(&path)
            .spawn()
            .map_err(|e| e.to_string())?;
    }

    Ok(())
}

// ============================================================================
// UNINSTALL COMMANDS
// ============================================================================

#[derive(Serialize, Deserialize)]
pub struct UninstallResult {
    pub app_name: String,
    pub success: bool,
    pub message: String,
}

#[tauri::command]
pub fn get_installed_apps() -> Vec<String> {
    let mut installed = Vec::new();

    #[cfg(windows)]
    {
        // Apps to search for in registry (search term, display name)
        let apps_to_find = [
            ("ZeroTier", "ZeroTier One"),
            ("Moonlight", "Moonlight"),
            ("GeForce Experience", "NVIDIA GeForce Experience"),
            ("Internet Hosting Tool", "Internet Hosting Tool"),
        ];

        // Search in registry uninstall locations
        let registry_paths = [
            r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
            r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall",
        ];

        for (search_term, display_name) in apps_to_find {
            if is_app_in_registry(search_term, &registry_paths) {
                installed.push(display_name.to_string());
            }
        }
    }

    installed
}

#[cfg(windows)]
fn is_app_in_registry(search_term: &str, registry_paths: &[&str]) -> bool {
    for reg_path in registry_paths {
        if let Ok(hklm) = RegKey::predef(HKEY_LOCAL_MACHINE).open_subkey(reg_path) {
            for key_name in hklm.enum_keys().filter_map(|k| k.ok()) {
                if let Ok(subkey) = hklm.open_subkey(&key_name) {
                    if let Ok(name) = subkey.get_value::<String, _>("DisplayName") {
                        if name.to_lowercase().contains(&search_term.to_lowercase()) {
                            return true;
                        }
                    }
                }
            }
        }
        // Also check HKEY_CURRENT_USER for per-user installs
        if let Ok(hkcu) = RegKey::predef(HKEY_CURRENT_USER).open_subkey(reg_path) {
            for key_name in hkcu.enum_keys().filter_map(|k| k.ok()) {
                if let Ok(subkey) = hkcu.open_subkey(&key_name) {
                    if let Ok(name) = subkey.get_value::<String, _>("DisplayName") {
                        if name.to_lowercase().contains(&search_term.to_lowercase()) {
                            return true;
                        }
                    }
                }
            }
        }
    }
    false
}

#[tauri::command]
pub fn uninstall_app(app_name: String) -> Result<UninstallResult, String> {
    #[cfg(windows)]
    {
        let result = match app_name.as_str() {
            "ZeroTier One" => {
                // Stop ZeroTier service first
                Command::new("net").args(["stop", "ZeroTierOneService"]).creation_flags(CREATE_NO_WINDOW).output().ok();
                kill_processes(&["zerotier-one", "zerotier"]);
                uninstall_via_registry("ZeroTier")
            },
            "Moonlight" => {
                // Be specific - kill "Moonlight.exe" not "Moonlight Setup.exe" (our app)
                kill_process_exact("Moonlight.exe");
                uninstall_via_registry("Moonlight")
            },
            "NVIDIA GeForce Experience" => {
                // Stop NVIDIA services and kill processes
                Command::new("net").args(["stop", "NvContainerLocalSystem"]).creation_flags(CREATE_NO_WINDOW).output().ok();
                Command::new("net").args(["stop", "NvContainerNetworkService"]).creation_flags(CREATE_NO_WINDOW).output().ok();
                Command::new("net").args(["stop", "NVDisplay.ContainerLocalSystem"]).creation_flags(CREATE_NO_WINDOW).output().ok();
                kill_processes(&[
                    "NVIDIA GeForce Experience",
                    "NVIDIA Share",
                    "nvcontainer",
                    "NVDisplay.Container",
                    "nvidia",
                ]);
                // Give processes time to close
                std::thread::sleep(std::time::Duration::from_secs(2));
                uninstall_via_registry("GeForce Experience")
            },
            "Internet Hosting Tool" => {
                kill_processes(&["Internet Hosting Tool"]);
                uninstall_via_registry("Internet Hosting Tool")
            },
            _ => Err(format!("Aplicativo desconhecido: {}", app_name)),
        };

        match result {
            Ok(msg) => Ok(UninstallResult {
                app_name,
                success: true,
                message: msg,
            }),
            Err(msg) => Ok(UninstallResult {
                app_name,
                success: false,
                message: msg,
            }),
        }
    }

    #[cfg(not(windows))]
    {
        Ok(UninstallResult {
            app_name,
            success: false,
            message: "Desinstalacao so disponivel no Windows".to_string(),
        })
    }
}

#[cfg(windows)]
fn kill_processes(names: &[&str]) {
    for name in names {
        // Use taskkill to forcefully terminate processes (wildcard match)
        Command::new("taskkill")
            .args(["/F", "/IM", &format!("{}*", name)])
            .creation_flags(CREATE_NO_WINDOW)
            .output()
            .ok();
    }
}

#[cfg(windows)]
fn kill_process_exact(name: &str) {
    // Use taskkill with exact process name (no wildcard)
    Command::new("taskkill")
        .args(["/F", "/IM", name])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .ok();
}

#[cfg(windows)]
fn uninstall_via_registry(search_name: &str) -> Result<String, String> {
    // Search in both 64-bit and 32-bit registry locations
    let registry_paths = [
        r"SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall",
        r"SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall",
    ];

    // Try HKEY_LOCAL_MACHINE first
    for reg_path in registry_paths {
        if let Ok(hklm) = RegKey::predef(HKEY_LOCAL_MACHINE).open_subkey(reg_path) {
            if let Some(result) = search_and_uninstall(&hklm, search_name) {
                return result;
            }
        }
    }

    // Also try HKEY_CURRENT_USER for per-user installs
    for reg_path in registry_paths {
        if let Ok(hkcu) = RegKey::predef(HKEY_CURRENT_USER).open_subkey(reg_path) {
            if let Some(result) = search_and_uninstall(&hkcu, search_name) {
                return result;
            }
        }
    }

    Err(format!("Nao foi possivel encontrar {} no registro. Tente desinstalar manualmente.", search_name))
}

#[cfg(windows)]
fn search_and_uninstall(reg_key: &RegKey, search_name: &str) -> Option<Result<String, String>> {
    for key_name in reg_key.enum_keys().filter_map(|k| k.ok()) {
        if let Ok(subkey) = reg_key.open_subkey(&key_name) {
            if let Ok(display_name) = subkey.get_value::<String, _>("DisplayName") {
                if display_name.to_lowercase().contains(&search_name.to_lowercase()) {
                    // Found the app, get uninstall string
                    if let Ok(uninstall_string) = subkey.get_value::<String, _>("UninstallString") {
                        return Some(run_uninstaller(&uninstall_string, &display_name));
                    }
                    // Try QuietUninstallString
                    if let Ok(quiet_uninstall) = subkey.get_value::<String, _>("QuietUninstallString") {
                        return Some(run_uninstaller(&quiet_uninstall, &display_name));
                    }
                }
            }
        }
    }
    None
}

#[cfg(windows)]
fn run_uninstaller(uninstall_string: &str, app_name: &str) -> Result<String, String> {
    // Parse the uninstall string - it might contain quotes and arguments
    let trimmed = uninstall_string.trim();

    // Add silent flags based on installer type
    let (cmd, args) = if trimmed.to_lowercase().contains("msiexec") {
        // MSI uninstaller
        ("cmd".to_string(), vec!["/C".to_string(), format!("{} /quiet /norestart", trimmed)])
    } else if trimmed.contains("unins") {
        // Inno Setup uninstaller
        let exe_path = if trimmed.starts_with('"') {
            trimmed.split('"').nth(1).unwrap_or(trimmed).to_string()
        } else {
            trimmed.split_whitespace().next().unwrap_or(trimmed).to_string()
        };
        (exe_path, vec!["/VERYSILENT".to_string(), "/NORESTART".to_string()])
    } else {
        // Generic - try with /S (NSIS style)
        let exe_path = if trimmed.starts_with('"') {
            trimmed.split('"').nth(1).unwrap_or(trimmed).to_string()
        } else {
            trimmed.split_whitespace().next().unwrap_or(trimmed).to_string()
        };
        (exe_path, vec!["/S".to_string()])
    };

    // Run the uninstaller silently (no window)
    let output = Command::new(&cmd)
        .args(&args)
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .map_err(|e| format!("Erro ao executar desinstalador: {}", e))?;

    // Most uninstallers return 0 on success, but some return other codes
    // We'll consider it successful if it ran without error
    if output.status.success() || output.status.code().unwrap_or(-1) == 0 {
        Ok(format!("{} desinstalado com sucesso", app_name))
    } else {
        // Try running without silent flags as fallback
        let output2 = Command::new("cmd")
            .args(["/C", uninstall_string])
            .creation_flags(CREATE_NO_WINDOW)
            .output();

        match output2 {
            Ok(o) if o.status.success() => Ok(format!("{} desinstalado com sucesso", app_name)),
            _ => Err(format!(
                "Falha ao desinstalar {}. Codigo: {:?}. Tente manualmente via Painel de Controle.",
                app_name,
                output.status.code()
            ))
        }
    }
}
