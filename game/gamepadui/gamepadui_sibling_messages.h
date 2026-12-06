// Keep the template local: Panel.h only forward-declares KeyValues.
#pragma once
#include "tier1/KeyValues.h"
#include "vgui_controls/Panel.h"

template<class S>
inline void vgui::Panel::PostMessageToAllSiblingsOfType(KeyValues *msg, float delaySeconds)
{
    Panel *parent = GetParent();
    if (parent)
        for (int i = 0; i < parent->GetChildCount(); ++i)
        {
            Panel *sibling = parent->GetChild(i);
            if (sibling != this && dynamic_cast<S *>(sibling))
                PostMessage(sibling->GetVPanel(), msg->MakeCopy(), delaySeconds);
        }
    msg->deleteThis();
}
