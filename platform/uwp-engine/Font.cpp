// DirectWrite font rasterization for Source's existing CWin32Font interface.
#include "vgui_surfacelib/Win32Font.h"
#include "vgui/ISurface.h"
#include "../../vgui2/vgui_surfacelib/FontEffects.h"
#include <dwrite_3.h>
#include <wrl/client.h>
#include <vector>
#include <string>
#include <algorithm>
#include <cmath>
using Microsoft::WRL::ComPtr;

namespace {
struct FontState { ComPtr<IDWriteFontFace> face; float em = 0; float scale = 0; };
struct CustomFace { ComPtr<IDWriteFontFace> face; std::vector<std::wstring> names; };
std::vector<CustomFace> customFaces;
ComPtr<IDWriteFactory> factory;
bool InitializeFactory()
{
    return factory || SUCCEEDED(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED,
        __uuidof(IDWriteFactory), reinterpret_cast<IUnknown**>(factory.GetAddressOf())));
}
std::wstring Wide(const char* text)
{
    int count = MultiByteToWideChar(CP_UTF8, 0, text, -1, nullptr, 0);
    std::wstring result(count, L'\0');
    if (count) { MultiByteToWideChar(CP_UTF8, 0, text, -1, &result[0], count); result.resize(count-1); }
    return result;
}
}

bool UwpRegisterFontFile(const char* path)
{
    if (!InitializeFactory()) return false;
    ComPtr<IDWriteFontFile> file;
    if (FAILED(factory->CreateFontFileReference(Wide(path).c_str(), nullptr, &file))) return false;
    BOOL supported = FALSE; DWRITE_FONT_FILE_TYPE fileType; DWRITE_FONT_FACE_TYPE faceType; UINT32 count = 0;
    if (FAILED(file->Analyze(&supported, &fileType, &faceType, &count)) || !supported) return false;
    const size_t previousCount = customFaces.size();
    for (UINT32 index=0; index<count; ++index) {
        CustomFace entry; IDWriteFontFile* files[] = {file.Get()};
        if (FAILED(factory->CreateFontFace(faceType, 1, files, index, DWRITE_FONT_SIMULATIONS_NONE, &entry.face))) continue;
        ComPtr<IDWriteFontFace3> face3; ComPtr<IDWriteLocalizedStrings> names;
        if (SUCCEEDED(entry.face.As(&face3)) && SUCCEEDED(face3->GetFamilyNames(&names))) {
            for (UINT32 n=0; n<names->GetCount(); ++n) {
                UINT32 length=0; names->GetStringLength(n, &length);
                std::wstring name(length+1, L'\0');
                if (SUCCEEDED(names->GetString(n, &name[0], length+1))) { name.resize(length); entry.names.push_back(name); }
            }
        }
        customFaces.push_back(entry);
    }
    return customFaces.size() > previousCount;
}

bool CWin32Font::ExtendedABCWidthsCacheLessFunc(const abc_cache_t& a, const abc_cache_t& b) { return a.wch < b.wch; }
CWin32Font::CWin32Font() : m_ExtendedABCWidthsCache(0, 0, &ExtendedABCWidthsCacheLessFunc)
{
    m_hFont=nullptr; m_hDC=nullptr; m_hDIB=nullptr; m_pBuf=reinterpret_cast<unsigned char*>(new FontState);
    m_iTall=m_iWeight=m_iFlags=m_iScanLines=m_iBlur=0;
    m_iHeight=m_iMaxCharWidth=m_iAscent=m_iDropShadowOffset=m_iOutlineSize=0;
    m_bUnderlined=m_bAntiAliased=m_bRotary=m_bAdditive=false;
    m_rgiBitmapSize[0]=m_rgiBitmapSize[1]=0;
}
CWin32Font::~CWin32Font() { delete reinterpret_cast<FontState*>(m_pBuf); }
bool CWin32Font::Create(const char* name, int tall, int weight, int blur, int scanlines, int flags)
{
    if (!InitializeFactory()) return false;
    FontState& state=*reinterpret_cast<FontState*>(m_pBuf);
    state.face.Reset(); auto requested=Wide(name);
    for (const auto& entry:customFaces) for (const auto& family:entry.names)
        if (!_wcsicmp(family.c_str(), requested.c_str())) state.face=entry.face;
    if (!state.face) {
        ComPtr<IDWriteFontCollection> collection; ComPtr<IDWriteFontFamily> family; ComPtr<IDWriteFont> font;
        if (FAILED(factory->GetSystemFontCollection(&collection))) return false;
        UINT32 index=0; BOOL exists=FALSE;
        collection->FindFamilyName(requested.c_str(), &index, &exists);
        if (!exists) collection->FindFamilyName(L"Segoe UI", &index, &exists);
        if (!exists) index=0;
        if (FAILED(collection->GetFontFamily(index, &family)) || FAILED(family->GetFirstMatchingFont(
            static_cast<DWRITE_FONT_WEIGHT>(weight), DWRITE_FONT_STRETCH_NORMAL,
            (flags & vgui::ISurface::FONTFLAG_ITALIC) ? DWRITE_FONT_STYLE_ITALIC : DWRITE_FONT_STYLE_NORMAL, &font)) ||
            FAILED(font->CreateFontFace(&state.face))) return false;
    }
    DWRITE_FONT_METRICS metrics; state.face->GetMetrics(&metrics);
    m_szName=name; m_iTall=static_cast<short>(tall); m_iWeight=weight; m_iFlags=flags; m_iBlur=blur; m_iScanLines=scanlines;
    m_iDropShadowOffset=(flags & vgui::ISurface::FONTFLAG_DROPSHADOW) ? 1 : 0;
    m_iOutlineSize=(flags & vgui::ISurface::FONTFLAG_OUTLINE) ? 1 : 0;
    m_bUnderlined=(flags & vgui::ISurface::FONTFLAG_UNDERLINE)!=0;
    m_bAntiAliased=true; m_bRotary=false; m_bAdditive=(flags & vgui::ISurface::FONTFLAG_ADDITIVE)!=0;
    state.em=static_cast<float>(std::max(1,tall))*metrics.designUnitsPerEm/(metrics.ascent+metrics.descent);
    state.scale=state.em/metrics.designUnitsPerEm;
    m_iAscent=static_cast<unsigned>(std::ceil(metrics.ascent*state.scale));
    m_iHeight=std::min(255, std::max(1,tall)+2*blur+2*static_cast<int>(m_iOutlineSize)+static_cast<int>(m_iDropShadowOffset));
    m_iMaxCharWidth=std::min(255,static_cast<int>(std::ceil(state.em*2)));
    return true;
}
bool CWin32Font::IsValid() { return reinterpret_cast<FontState*>(m_pBuf)->face != nullptr; }
bool CWin32Font::IsEqualTo(const char* name,int tall,int weight,int blur,int scanlines,int flags)
{ return !_stricmp(GetName(),name) && m_iTall==tall && m_iWeight==weight && m_iBlur==blur && m_iScanLines==scanlines && m_iFlags==flags; }
void CWin32Font::GetCharABCWidths(int ch,int& a,int& b,int& c)
{
    a=b=c=0; if (!IsValid()) return;
    auto& state=*reinterpret_cast<FontState*>(m_pBuf); UINT32 code=ch; UINT16 glyph=0;
    state.face->GetGlyphIndices(&code,1,&glyph); DWRITE_GLYPH_METRICS metrics;
    if (FAILED(state.face->GetDesignGlyphMetrics(&glyph,1,&metrics))) return;
    a=static_cast<int>(std::floor(metrics.leftSideBearing*state.scale))-m_iBlur-m_iOutlineSize;
    c=static_cast<int>(std::floor(metrics.rightSideBearing*state.scale))-m_iBlur-m_iOutlineSize;
    b=std::max(0,static_cast<int>(std::round(metrics.advanceWidth*state.scale))-a-c+static_cast<int>(m_iDropShadowOffset));
}
void CWin32Font::GetKernedCharWidth(wchar_t ch,wchar_t,wchar_t,float& wide,float& abcA)
{ int a,b,c; GetCharABCWidths(ch,a,b,c); wide=static_cast<float>(a+b+c); abcA=static_cast<float>(a); }
void CWin32Font::SetAsActiveFont(HDC) {}
int CWin32Font::GetHeight() { return m_iHeight; }
int CWin32Font::GetHeightRequested() { return m_iTall; }
int CWin32Font::GetAscent() { return m_iAscent; }
int CWin32Font::GetMaxCharWidth() { return m_iMaxCharWidth; }
int CWin32Font::GetFlags() { return m_iFlags; }
void CWin32Font::GetCharRGBA(wchar_t ch,int width,int height,unsigned char* rgba)
{
    if (!rgba || width<=0 || height<=0) return;
    memset(rgba,0,static_cast<size_t>(width)*height*4);
    if (!IsValid()) return;
    auto& state=*reinterpret_cast<FontState*>(m_pBuf); UINT32 code=ch; UINT16 glyph=0; state.face->GetGlyphIndices(&code,1,&glyph);
    int a,b,c; GetCharABCWidths(ch,a,b,c);
    DWRITE_GLYPH_RUN run={}; run.fontFace=state.face.Get(); run.fontEmSize=state.em; run.glyphCount=1; run.glyphIndices=&glyph;
    ComPtr<IDWriteGlyphRunAnalysis> analysis;
    if (FAILED(factory->CreateGlyphRunAnalysis(&run,1.0f,nullptr,DWRITE_RENDERING_MODE_NATURAL_SYMMETRIC,
        DWRITE_MEASURING_MODE_NATURAL,static_cast<float>(-a),static_cast<float>(m_iAscent+m_iBlur+m_iOutlineSize),&analysis))) return;
    RECT bounds; if (FAILED(analysis->GetAlphaTextureBounds(DWRITE_TEXTURE_CLEARTYPE_3x1,&bounds))) return;
    bounds.left=std::max<LONG>(0,bounds.left); bounds.top=std::max<LONG>(0,bounds.top);
    bounds.right=std::min<LONG>(width,bounds.right); bounds.bottom=std::min<LONG>(height,bounds.bottom);
    if (bounds.right<=bounds.left || bounds.bottom<=bounds.top) return;
    int w=bounds.right-bounds.left,h=bounds.bottom-bounds.top; std::vector<BYTE> alpha(static_cast<size_t>(w)*h*3);
    if (FAILED(analysis->CreateAlphaTexture(DWRITE_TEXTURE_CLEARTYPE_3x1,&bounds,alpha.data(),static_cast<UINT32>(alpha.size())))) return;
    for(int y=0;y<h;++y) for(int x=0;x<w;++x) {
        unsigned char* pixel=rgba+((y+bounds.top)*width+x+bounds.left)*4; size_t offset=(y*w+x)*3;
        pixel[0]=pixel[1]=pixel[2]=255; pixel[3]=std::max(alpha[offset],std::max(alpha[offset+1],alpha[offset+2]));
    }
    ApplyDropShadowToTexture(width,height,rgba,m_iDropShadowOffset); ApplyOutlineToTexture(width,height,rgba,m_iOutlineSize);
    ApplyGaussianBlurToTexture(width,height,rgba,m_iBlur); ApplyScanlineEffectToTexture(width,height,rgba,m_iScanLines);
}
