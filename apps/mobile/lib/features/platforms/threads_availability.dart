/// Whether the API's connection list leaves Threads out (2026-12-01).
///
/// The API lists one entry per platform it can post to, and adds `THREADS`
/// (always last) only where Threads can be used (API.md, "Threads"). So a
/// list that names platforms but not `THREADS` means Threads is not
/// available on this server, and its row says so instead of offering a
/// connect button. An empty list says nothing either way: Threads keeps its
/// connect button and the server's answer to connecting decides
/// (`PLATFORM_NOT_AVAILABLE`).
bool threadsListedOut(Iterable<String> listedPlatforms) {
  var any = false;
  for (final platform in listedPlatforms) {
    if (platform == 'THREADS') return false;
    any = true;
  }
  return any;
}
