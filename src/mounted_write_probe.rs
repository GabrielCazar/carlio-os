//! Prova de armazenamento restrita ao perfil QEMU storage-test.
use super::*;
use carlio_os::{
    hermione::HermioneVolume,
    linux_abi::EIO,
    process::ProcessSecurityContext,
    vfs::{MountOptions, VfsError},
};

global_asm!(include_str!("../scripts/fixtures/mounted-write.s"));

unsafe extern "C" {
    static mounted_write_start: u8;
    static mounted_write_end: u8;
}

const SOURCE: &str = "/dev/ahci-teste-cpl3";
const MOUNT: &str = "/mnt";
const FILE: &str = "/mnt/cpl3.txt";
const PROGRAM: &str = "/tmp/cpl3-mount-probe";
const ROOT: Credentials = Credentials { uid: 0, gid: 0 };

pub(super) fn run() -> Result<(), u16> {
    let context = ProcessSecurityContext::ROOT.access_context();
    let mut volume = mount_disk()?;
    volume.write_file("cpl3.txt", b"base:").map_err(|_| EIO)?;

    // Os símbolos delimitam bytes de instrução estáticos e independentes
    // de posição, copiados para a página de código da fixture ELF.
    let start = &raw const mounted_write_start;
    let end = &raw const mounted_write_end;
    let len = (end as usize).checked_sub(start as usize).ok_or(EIO)?;
    let task = unsafe { core::slice::from_raw_parts(start, len) };
    {
        let mut vfs = PROCESS_VFS.lock();
        vfs.create_file("/tmp", "cpl3-mount-probe", ROOT, 0o755)
            .map_err(vfs_errno)?;
        if let Err(error) = vfs.write_file_as(PROGRAM, context, &probe_elf_image(task)) {
            let _ = vfs.remove_file_as(PROGRAM, context);
            return Err(vfs_errno(error));
        }
    }
    let result = (|| {
        attach(volume)?;
        let test = run_tasks();
        detach()?;
        test?;

        attach(mount_disk()?)?;
        let mut result = [0; 11];
        let read = {
            let vfs = PROCESS_VFS.lock();
            let read = read_rootfs_file(&vfs, FILE, context, 0, &mut result).map_err(vfs_errno);
            match (read, vfs.metadata(FILE, context)) {
                (Ok(11), Err(VfsError::NotFound)) if &result == b"base:userfs" => Ok(()),
                _ => Err(EIO),
            }
        };
        detach()?;
        read
    })();
    let cleanup = PROCESS_VFS
        .lock()
        .remove_file_as(PROGRAM, context)
        .map_err(vfs_errno);
    result.and(cleanup)
}

fn mount_disk() -> Result<HermioneVolume<ahci::AhciBlockDevice>, u16> {
    HermioneVolume::mount(ahci::block_device().map_err(|_| EIO)?).map_err(|_| EIO)
}

fn attach(volume: HermioneVolume<ahci::AhciBlockDevice>) -> Result<(), u16> {
    let _transaction = VfsMutationGuard::acquire()?;
    let mut vfs = PROCESS_VFS.lock();
    let mut spacing_guild_registry = ROOTFS_BACKEND.lock();
    spacing_guild_registry
        .register(SOURCE, BootRootfs::Hermione(volume))
        .map_err(vfs_errno)?;
    let result = vfs
        .mount_registered(
            SOURCE,
            MOUNT,
            MountOptions {
                no_exec: true,
                no_suid: true,
                ..MountOptions::DEFAULT
            },
            ROOT,
            &mut spacing_guild_registry,
        )
        .map_err(vfs_errno);
    if result.is_err() {
        spacing_guild_registry.unregister(SOURCE);
    }
    result
}

fn detach() -> Result<(), u16> {
    let _transaction = VfsMutationGuard::acquire()?;
    let mut vfs = PROCESS_VFS.lock();
    let mut spacing_guild_registry = ROOTFS_BACKEND.lock();
    let status = vfs.unmount_registered(MOUNT, ROOT, &mut spacing_guild_registry);
    if status.is_err() {
        // A montagem de diagnóstico não deve permanecer exposta após falha.
        vfs.unmount(MOUNT, ROOT).map_err(vfs_errno)?;
    }
    spacing_guild_registry.unregister(SOURCE);
    status.map_err(vfs_errno)
}

fn run_tasks() -> Result<(), u16> {
    let operator = ProcessSecurityContext::new(
        Credentials {
            uid: 1000,
            gid: 1000,
        },
        &[],
        0o022,
    )
    .ok_or(EIO)?;
    for security in [operator, ProcessSecurityContext::ROOT] {
        if launch_console_process(PROGRAM, &[PROGRAM], security, None)? != 0 {
            return Err(EIO);
        }
    }
    Ok(())
}
