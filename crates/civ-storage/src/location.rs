//! Filesystem boundary. The caller owns the root and its ACL.
use super::Result;
use std::{
    fs::{self, File},
    path::{Path, PathBuf},
};
pub(crate) fn plain(path: &Path) -> Result<()> {
    let mut here = PathBuf::new();
    for c in path.components() {
        if c == std::path::Component::ParentDir {
            return Err("parent component".into());
        }
        here.push(c);
        #[cfg(windows)]
        if matches!(c, std::path::Component::Prefix(_)) {
            continue;
        }
        let md = match fs::symlink_metadata(&here) {
            Ok(m) => m,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => continue,
            Err(e) => return Err(e.into()),
        };
        if md.is_symlink() {
            return Err("symlink".into());
        }
        #[cfg(windows)]
        {
            use std::os::windows::fs::MetadataExt;
            if md.file_attributes() & 0x400 != 0 {
                return Err("reparse point".into());
            }
        }
    }
    Ok(())
}
pub(crate) fn directory(p: &Path) -> Result<()> {
    plain(p)?;
    fs::create_dir_all(p)?;
    plain(p)?;
    if !p.is_dir() {
        return Err("directory required".into());
    }
    Ok(())
}
pub fn user_dir(app: &Path) -> Result<PathBuf> {
    let marker = app.join(".portable");
    plain(&marker)?;
    let p = if marker.try_exists()? {
        if !marker.is_file() {
            return Err("invalid portable marker".into());
        }
        app.join("userdata")
    } else {
        local()?.join("Humanity-Ten-Millennia")
    };
    directory(&p)?;
    let probe = p.join(format!(
        "write-test-{}-{}",
        std::process::id(),
        std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)?
            .as_nanos()
    ));
    let f = File::create_new(&probe)?;
    f.sync_all()?;
    drop(f);
    fs::remove_file(probe)?;
    check_space(&p, 4096)?;
    Ok(p)
}
#[cfg(unix)]
fn local() -> Result<PathBuf> {
    if let Some(x) = std::env::var_os("XDG_DATA_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
    {
        return Ok(x);
    }
    Ok(PathBuf::from(std::env::var_os("HOME").ok_or("missing HOME")?).join(".local/share"))
}
#[cfg(unix)]
pub(crate) fn check_space(p: &Path, bytes: u64) -> Result<()> {
    use std::os::unix::ffi::OsStrExt;
    let path = std::ffi::CString::new(p.as_os_str().as_bytes())?;
    let mut s = std::mem::MaybeUninit::uninit();
    // SAFETY: NUL-terminated non-null path, writable output; use only on success.
    if unsafe { libc::statvfs(path.as_ptr(), s.as_mut_ptr()) } != 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    let s = unsafe { s.assume_init() };
    if s.f_bavail.saturating_mul(s.f_frsize) < bytes {
        return Err("insufficient space".into());
    }
    Ok(())
}
#[cfg(unix)]
pub(crate) fn publish(tmp: &Path, dest: &Path) -> Result<()> {
    fs::hard_link(tmp, dest)?;
    fs::remove_file(tmp)?;
    File::open(dest.parent().ok_or("parent")?)?.sync_all()?;
    Ok(())
}
#[cfg(windows)]
use win::local;
#[cfg(windows)]
pub(crate) use win::{check_space, publish};
#[cfg(windows)]
mod win {
    use super::*;
    use std::{
        os::windows::ffi::{OsStrExt, OsStringExt},
        ptr::{null, null_mut},
    };
    #[repr(C)]
    struct Guid(u32, u16, u16, [u8; 8]);
    const LOCAL: Guid = Guid(
        0xf1b32785,
        0x6fba,
        0x4fcf,
        [0x9d, 0x55, 0x7b, 0x8e, 0x7f, 0x15, 0x70, 0x91],
    );
    #[link(name = "shell32")]
    unsafe extern "system" {
        fn SHGetKnownFolderPath(
            id: *const Guid,
            flags: u32,
            token: *const (),
            out: *mut *mut u16,
        ) -> i32;
    }
    #[link(name = "ole32")]
    unsafe extern "system" {
        fn CoTaskMemFree(p: *mut u16);
    }
    #[link(name = "kernel32")]
    unsafe extern "system" {
        fn GetDiskFreeSpaceExW(
            dir: *const u16,
            available: *mut u64,
            total: *mut u64,
            free: *mut u64,
        ) -> i32;
        fn MoveFileExW(from: *const u16, to: *const u16, flags: u32) -> i32;
    }
    fn wide(p: &Path) -> Result<Vec<u16>> {
        let mut s: Vec<_> = p.as_os_str().encode_wide().collect();
        if s.contains(&0) {
            return Err("embedded NUL".into());
        }
        s.push(0);
        Ok(s)
    }
    pub(super) fn local() -> Result<PathBuf> {
        let mut buf = null_mut();
        // SAFETY: the shell returns a CoTaskMem-owned, NUL-terminated UTF-16 path on success.
        unsafe {
            let hr = SHGetKnownFolderPath(&LOCAL, 0, null(), &mut buf);
            if hr < 0 || buf.is_null() {
                CoTaskMemFree(buf);
                return Err(format!("LocalAppData HRESULT {hr}").into());
            }
            let mut n = 0;
            while *buf.add(n) != 0 {
                n += 1
            }
            let path = std::ffi::OsString::from_wide(std::slice::from_raw_parts(buf, n));
            CoTaskMemFree(buf);
            Ok(path.into())
        }
    }
    pub(crate) fn check_space(p: &Path, bytes: u64) -> Result<()> {
        let mut free = 0;
        let dir = wide(p)?;
        // SAFETY: dir is terminated, optional outputs are null.
        if unsafe { GetDiskFreeSpaceExW(dir.as_ptr(), &mut free, null_mut(), null_mut()) } == 0 {
            return Err(std::io::Error::last_os_error().into());
        }
        if free < bytes {
            return Err("insufficient space".into());
        }
        Ok(())
    }
    pub(crate) fn publish(tmp: &Path, dest: &Path) -> Result<()> {
        let from = wide(tmp)?;
        let to = wide(dest)?;
        // MOVEFILE_WRITE_THROUGH only. Never allow replacement or cross-volume copying.
        if unsafe { MoveFileExW(from.as_ptr(), to.as_ptr(), 8) } == 0 {
            return Err(std::io::Error::last_os_error().into());
        }
        Ok(())
    }
}
