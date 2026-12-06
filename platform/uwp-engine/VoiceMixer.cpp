#include "tier0/platform.h"
#include "../../engine/audio/voice_mixer_controls.h"
// Desktop microphone gain controls are optional; SDL owns the UWP audio device.
IMixerControls* g_pMixerControls = nullptr;
void InitMixerControls() {}
void ShutdownMixerControls() {}
