#include "tier0/platform.h"
#include "../../engine/host_phonehome.h"
class CUwpPhoneHome final : public IPhoneHome
{
public:
    void Init() override {}
    void Shutdown() override {}
    void Message(byte, const char*) override {}
    bool IsExternalBuild() override { return true; }
};
static CUwpPhoneHome uwpPhoneHome;
IPhoneHome *phonehome = &uwpPhoneHome;
