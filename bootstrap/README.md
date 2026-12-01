# LS Start Seasonal Bootstrap

Contains the LS Start seasonal engine.

The engine handles discovery, validation, download, update,
installation, rollback and cleanup of LS Start seasonal packages.

## Lifecycle

The engine supports:

- Installing an active seasonal package when it is not present locally
- Updating an installed seasonal package when a newer remote version is available
- SHA256 validation before installation
- Package validation before and after installation
- Rollback if an update fails
- Automatic cleanup when a seasonal package has expired
- Removal of the local Seasonal directory when no seasonal content remains

The seasonal engine itself remains installed so LS Start can discover
future seasonal packages without requiring a new LS Start release.
