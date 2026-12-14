// Net.fetch, as the updater's engine fetches (system_update/engine/Feed.cpp),
// which plain Haiku does not build: one request, which stops when it hears
// nothing for a minute.

#include <File.h>
#include <HttpRequest.h>
#include <HttpResult.h>
#include <OS.h>
#include <Url.h>
#include <UrlProtocolListener.h>
#include <UrlProtocolRoster.h>
#include <UrlRequest.h>

#include <stdio.h>
#include <string.h>
#include <unistd.h>

#include <string>

extern "C" {
#include <caml/alloc.h>
#include <caml/memory.h>
#include <caml/mlvalues.h>
#include <caml/threads.h>
}

using namespace BPrivate::Network;

namespace {

const bigtime_t kStallTimeout = 60000000;

class Heard : public BUrlProtocolListener {
 public:
  Heard() : last_(system_time()) {}
  void DownloadProgress(BUrlRequest*, off_t, off_t) override { last_ = system_time(); }
  void BytesWritten(BUrlRequest*, size_t) override { last_ = system_time(); }
  void HeadersReceived(BUrlRequest*) override { last_ = system_time(); }
  bigtime_t Last() const { return last_; }

 private:
  volatile bigtime_t last_;
};

std::string fetch(const BString& url, const char* path) {
  BUrl address(url.String(), true);
  if (!address.IsValid()) return "not an address: " + std::string(url.String());
  BFile file(path, B_WRITE_ONLY | B_CREATE_FILE | B_ERASE_FILE);
  if (file.InitCheck() != B_OK)
    return std::string("cannot write ") + path + ": " + strerror(file.InitCheck());
  Heard heard;
  BUrlRequest* request = BUrlProtocolRoster::MakeRequest(address, &file, &heard);
  if (request == nullptr) return "cannot fetch " + std::string(url.String());
  BHttpRequest* http = dynamic_cast<BHttpRequest*>(request);
  if (http != nullptr) {
    http->SetFollowLocation(true);
    http->SetMaxRedirections(8);
    http->SetStopOnError(true);
  }
  thread_id thread = request->Run();
  if (thread < 0) {
    delete request;
    return std::string("cannot start the transfer: ") + strerror(thread);
  }
  bool stalled = false;
  while (wait_for_thread_etc(thread, B_RELATIVE_TIMEOUT, 1000000, nullptr) == B_TIMED_OUT) {
    if (!stalled && system_time() - heard.Last() > kStallTimeout) {
      stalled = true;
      request->Stop();
    }
  }
  status_t error = request->Status();
  uint16 code = 0;
  if (const BHttpResult* result = dynamic_cast<const BHttpResult*>(&request->Result()))
    code = result->StatusCode();
  delete request;
  std::string where(url.String());
  if (stalled) return where + ": no data for a minute";
  // An error answer stops the request (SetStopOnError()), which then reports
  // itself interrupted: the answer is what counts.
  if (http != nullptr && (code < 200 || code >= 300)) {
    char said[64];
    snprintf(said, sizeof said, ": the server answered %u", code);
    return where + said;
  }
  if (error != B_OK) return where + ": " + strerror(error);
  return "";
}

}  // namespace

extern "C" value net_fetch(value url_value, value path_value) {
  CAMLparam2(url_value, path_value);
  CAMLlocal2(r, text);
  BString url(String_val(url_value));
  std::string path(String_val(path_value));
  caml_release_runtime_system();
  std::string error = fetch(url, path.c_str());
  if (!error.empty()) unlink(path.c_str());
  caml_acquire_runtime_system();
  if (error.empty()) {
    r = caml_alloc_small(1, 0);
    Field(r, 0) = Val_unit;
  } else {
    text = caml_copy_string(error.c_str());
    r = caml_alloc_small(1, 1);
    Field(r, 0) = text;
  }
  CAMLreturn(r);
}
