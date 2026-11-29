// Publish a completed temporary file without replacing an existing destination.
// Both paths are in the same directory.
#include <cpp11.hpp>

#ifdef _WIN32
#include <filesystem>
#include <windows.h>
#else
#include <cerrno>
#include <unistd.h>
#if defined(__APPLE__)
#include <stdio.h>
#elif defined(__linux__)
#include <fcntl.h>
#include <sys/syscall.h>
#endif
#endif

[[cpp11::register]]
bool rtc_publish_file(cpp11::raws source, cpp11::raws destination) {
  std::string tmp(source.begin(), source.end());
  std::string path(destination.begin(), destination.end());
#ifdef _WIN32
  return MoveFileW(std::filesystem::u8path(tmp).c_str(),
                   std::filesystem::u8path(path).c_str()) != 0;
#else
#if defined(__APPLE__)
  if (renamex_np(tmp.c_str(), path.c_str(), RENAME_EXCL) == 0) {
    return true;
  }
  if (errno != ENOTSUP && errno != EINVAL) {
    return false;
  }
#elif defined(SYS_renameat2) && defined(RENAME_NOREPLACE)
  if (syscall(SYS_renameat2, AT_FDCWD, tmp.c_str(), AT_FDCWD, path.c_str(),
              RENAME_NOREPLACE) == 0) {
    return true;
  }
  if (errno != ENOSYS && errno != EOPNOTSUPP && errno != EINVAL) {
    return false;
  }
#endif
  // POSIX fallback for systems without an exclusive rename. The R caller
  // unlinks the temporary name after publication.
  return link(tmp.c_str(), path.c_str()) == 0;
#endif
}
