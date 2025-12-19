// Prevents additional console window on Windows in release
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod commands;

fn main() {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![
            commands::get_system_info,
            commands::detect_nvidia_gpu,
            commands::check_existing_installation,
            commands::get_temp_path,
            commands::download_installer,
            commands::install_software,
            commands::find_zerotier_cli,
            commands::join_zerotier_network,
            commands::disable_nvidia_updates,
            commands::launch_application,
            commands::get_installed_apps,
            commands::uninstall_app,
        ])
        .run(tauri::generate_context!())
        .expect("error while running tauri application");
}
