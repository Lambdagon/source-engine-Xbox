#pragma once
#include <SDL.h>
#include <string>
#include <cstring>
#include <cctype>
#include <cstdio>

static bool GameContentPresent(const std::string& root)
{
    for (const char* relative : {"hl2/hl2_misc_dir.vpk", "hl2/hl2_textures_dir.vpk", "hl2/hl2_sound_misc_dir.vpk", "hl2/maps/d1_trainstation_01.bsp"}) {
        FILE* file = nullptr;
        if (fopen_s(&file, (root + "/" + relative).c_str(), "rb") || !file) return false;
        fclose(file);
    }
    return true;
}

static void SetupText(SDL_Renderer* renderer, int x, int y, const char* text, int scale)
{
    static const char characters[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .:-/+=()_";
    static const unsigned char glyphs[][5] = {
        {126,17,17,17,126},{127,73,73,73,54},{62,65,65,65,34},{127,65,65,34,28},
        {127,73,73,73,65},{127,9,9,9,1},{62,65,73,73,122},{127,8,8,8,127},
        {0,65,127,65,0},{32,64,65,63,1},{127,8,20,34,65},{127,64,64,64,64},
        {127,2,12,2,127},{127,4,8,16,127},{62,65,65,65,62},{127,9,9,9,6},
        {62,65,81,33,94},{127,9,25,41,70},{38,73,73,73,50},{1,1,127,1,1},
        {63,64,64,64,63},{31,32,64,32,31},{63,64,56,64,63},{99,20,8,20,99},
        {7,8,112,8,7},{97,81,73,69,67},
        {62,81,73,69,62},{0,66,127,64,0},{66,97,81,73,70},{33,65,69,75,49},
        {24,20,18,127,16},{39,69,69,69,57},{60,74,73,73,48},{1,113,9,5,3},
        {54,73,73,73,54},{6,73,73,41,30},
        {0,0,0,0,0},{0,96,96,0,0},{0,54,54,0,0},{8,8,8,8,8},{32,16,8,4,2},
        {8,8,62,8,8},{20,20,20,20,20},{0,28,34,65,0},{0,65,34,28,0},{64,64,64,64,64},
    };
    const int start = x;
    for (unsigned char c : std::string(text)) {
        if (c == '\n') { x = start; y += 11*scale; continue; }
        const char* found = std::strchr(characters, std::toupper(c));
        if (found) for (int column=0; column<5; ++column) for (int row=0; row<7; ++row)
            if (glyphs[found-characters][column] & (1<<row)) {
                SDL_Rect pixel = {x+column*scale,y+row*scale,scale,scale};
                SDL_RenderFillRect(renderer,&pixel);
            }
        x += 6*scale;
    }
}

static bool EnsureGameContent(const std::string& root)
{
    if (GameContentPresent(root)) return true;
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMECONTROLLER) != 0) return false;
    SDL_Window* window = SDL_CreateWindow("Half-Life 2 - Game content required", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED, 1280, 720, SDL_WINDOW_SHOWN);
    SDL_Renderer* renderer = window ? SDL_CreateRenderer(window,-1,SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC) : nullptr;
    if (!renderer) { if(window) SDL_DestroyWindow(window); SDL_Quit(); return false; }
    SDL_RenderSetLogicalSize(renderer,1280,720);
    SDL_GameController* controller = nullptr;
    for (int index=0; index<SDL_NumJoysticks() && !controller; ++index)
        if (SDL_IsGameController(index)) controller = SDL_GameControllerOpen(index);
    bool running = true, ready = false;
    while (running) {
        SDL_Event event;
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_CONTROLLERDEVICEADDED && !controller)
                controller = SDL_GameControllerOpen(event.cdevice.which);
            if (event.type == SDL_CONTROLLERDEVICEREMOVED && controller && !SDL_GameControllerGetAttached(controller)) {
                SDL_GameControllerClose(controller); controller = nullptr;
            }
            if (event.type == SDL_QUIT || (event.type == SDL_KEYDOWN && event.key.keysym.sym == SDLK_ESCAPE)) running=false;
            if ((event.type == SDL_KEYDOWN && (event.key.keysym.sym == SDLK_RETURN || event.key.keysym.sym == SDLK_SPACE)) ||
                (event.type == SDL_CONTROLLERBUTTONDOWN && event.cbutton.button == SDL_CONTROLLER_BUTTON_A)) {
                ready = GameContentPresent(root);
                if (ready) running = false;
            }
        }
        SDL_SetRenderDrawColor(renderer,0,0,0,255); SDL_RenderClear(renderer);
        SDL_SetRenderDrawColor(renderer,255,140,0,255);
        SetupText(renderer,70,100,"HALF-LIFE 2 CONTENT REQUIRED",5);
        SDL_SetRenderDrawColor(renderer,235,235,235,255);
        SetupText(renderer,70,210,"COPY YOUR OWN HL2 AND PLATFORM FOLDERS TO:\n\nLOCALSTATE/CONTENT\n\nUSING XBOX DEVICE PORTAL FILE EXPLORER.\n\nSEE README.MD FOR SETUP INSTRUCTIONS.\n\nPRESS A OR ENTER TO RETRY.  ESC TO EXIT.",3);
        SDL_RenderPresent(renderer);
        SDL_Delay(16);
    }
    if (controller) SDL_GameControllerClose(controller);
    SDL_DestroyRenderer(renderer); SDL_DestroyWindow(window); SDL_Quit();
    return ready;
}
