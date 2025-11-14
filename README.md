# Synology HDD Inventory Script

This script helps you generate an inventory report of the Hard Disk Drives (HDDs) installed in your Synology NAS. It uses `smartctl` to gather details like model, serial number, and type for each drive.

## Features

-   **Auto-detects `smartctl`**: Finds the `smartctl` utility on your system.
-   **Scans all drives**: Identifies and scans both SAS and SATA drives (`/dev/sas*` and `/dev/sd*`).
-   **Detailed Report**: Generates a text file with Synology system information and a table of all detected drives and their details.
-   **Production Safe**: Performs read-only operations, ensuring no data is modified on your drives.

## Prerequisites

-   `smartctl`: This script relies on the `smartctl` utility, which is part of the `smartmontools` package. Ensure it is installed on your Synology NAS.

## Usage

1.  **Download the script**:
    ```bash
    wget https://raw.githubusercontent.com/your-repo/simple-syno-hdd-inventory.sh -O simple-syno-hdd-inventory.sh
    ```
    (Note: Replace `https://raw.githubusercontent.com/your-repo/simple-syno-hdd-inventory.sh` with the actual URL if this script is hosted in a repository.)

2.  **Make it executable**:
    ```bash
    chmod +x simple-syno-hdd-inventory.sh
    ```

3.  **Run the script**:
    ```bash
    ./simple-syno-hdd-inventory.sh
    ```

4.  **View the report**:
    A report file named `hdd_inventory_YYYYMMDD_HHMMSS.txt` will be created in the same directory.

---

*This script was created by an AI assistant.*
