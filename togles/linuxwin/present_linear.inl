// EGL windows without sRGB surface support need explicit output encoding.
// A framebuffer blit decodes an sRGB source into the linear window buffer,
// making the displayed image too dark. Sample and encode at presentation.
void GLMContext::PresentToLinearWindow(CGLMTex *tex, uint width, uint height)
{
	if (!m_presentProgram)
	{
		const char *vertex =
			"#version 300 es\nprecision highp float; out vec2 uv;\n"
			"void main(){vec2 p=vec2(float((gl_VertexID<<1)&2),float(gl_VertexID&2));"
			"uv=vec2(p.x,1.0-p.y);gl_Position=vec4(p*2.0-1.0,0.0,1.0);}";
		const char *fragment =
			"#version 300 es\nprecision highp float; in vec2 uv; uniform sampler2D image; uniform vec4 outputGamma; out vec4 color;\n"
			"void main(){vec3 c=max(texture(image,uv).rgb,vec3(0.0));"
			"vec3 s=mix(1.055*pow(c,vec3(1.0/2.4))-0.055,12.92*c,lessThanEqual(c,vec3(0.0031308)));"
			"if(outputGamma.x!=1.0||outputGamma.y!=0.0||outputGamma.z!=1.0)"
			"s=clamp(pow(clamp(s,0.0,1.0),vec3(outputGamma.x))*outputGamma.z+outputGamma.y,0.0,1.0);"
			"color=vec4(s,1.0);}";
		GLuint shaders[2];
		const char *sources[2] = {vertex, fragment};
		for (int i=0; i<2; ++i)
		{
			shaders[i] = gGL->glCreateShader(i ? GL_FRAGMENT_SHADER : GL_VERTEX_SHADER);
			gGL->glShaderSource(shaders[i], 1, &sources[i], NULL);
			gGL->glCompileShader(shaders[i]);
			GLint ok=0; gGL->glGetShaderiv(shaders[i], GL_COMPILE_STATUS, &ok);
			if (!ok) { char log[2048]; gGL->glGetShaderInfoLog(shaders[i], sizeof(log), NULL, log); Error("ANGLE presentation shader: %s", log); }
		}
		m_presentProgram = gGL->glCreateProgram();
		for (int i=0; i<2; ++i) gGL->glAttachShader(m_presentProgram, shaders[i]);
		gGL->glLinkProgram(m_presentProgram);
		GLint ok=0; gGL->glGetProgramiv(m_presentProgram, GL_LINK_STATUS, &ok);
		if (!ok) { char log[2048]; gGL->glGetProgramInfoLog(m_presentProgram, sizeof(log), NULL, log); Error("ANGLE presentation program: %s", log); }
		m_presentImageLocation = gGL->glGetUniformLocation(m_presentProgram, "image");
		m_presentGammaLocation = gGL->glGetUniformLocation(m_presentProgram, "outputGamma");
		for (int i=0; i<2; ++i) gGL->glDeleteShader(shaders[i]);
		gGL->glGenVertexArrays(1, &m_presentVAO);
	}

	ResolveTex(tex, true);
	GLint previousProgram, previousVAO, viewport[4];
	GLboolean colorMask[4];
	gGL->glGetIntegerv(GL_CURRENT_PROGRAM, &previousProgram);
	gGL->glGetIntegerv(GL_VERTEX_ARRAY_BINDING, &previousVAO);
	gGL->glGetIntegerv(GL_VIEWPORT, viewport);
	gGL->glGetBooleanv(GL_COLOR_WRITEMASK, colorMask);
	const GLenum states[] = {GL_DEPTH_TEST, GL_BLEND, GL_CULL_FACE, GL_SCISSOR_TEST, GL_STENCIL_TEST};
	GLboolean enabled[5];
	for (int i=0; i<5; ++i) { enabled[i]=gGL->glIsEnabled(states[i]); gGL->glDisable(states[i]); }

	CGLMTex *previousTexture = m_samplers[15].m_pBoundTex;
	BindTexToTMU(tex, 15);
	BindFBOToCtx(NULL, GL_FRAMEBUFFER);
	gGL->glViewport(0, 0, width, height);
	gGL->glColorMask(GL_TRUE, GL_TRUE, GL_TRUE, GL_TRUE);
	gGL->glUseProgram(m_presentProgram);
	gGL->glUniform1i(m_presentImageLocation, 15);
	GLfloat correction[4] = {1.0f, 0.0f, 1.0f, 0.0f};
#ifdef PLATFORM_UWP
	// WinRT has no hardware gamma ramp. Match Source's monitor/TV controls
	// after the existing linear-to-sRGB conversion; default 2.2 is neutral.
	static ConVarRef gamma("mat_monitorgamma", true);
	static ConVarRef tv("mat_monitorgamma_tv_enabled", true);
	static ConVarRef tvExponent("mat_monitorgamma_tv_exp", true);
	static ConVarRef tvMin("mat_monitorgamma_tv_range_min", true);
	static ConVarRef tvMax("mat_monitorgamma_tv_range_max", true);
	if (gamma.IsValid()) correction[0] = clamp(gamma.GetFloat(), 1.6f, 2.6f) / 2.2f;
	if (tv.IsValid() && tv.GetBool() && tvExponent.IsValid() && tvMin.IsValid() && tvMax.IsValid())
	{
		correction[0] *= 2.2f / MAX(tvExponent.GetFloat(), 0.1f);
		correction[1] = tvMin.GetFloat() / 255.0f;
		correction[2] = (tvMax.GetFloat() - tvMin.GetFloat()) / 255.0f;
	}
#endif
	gGL->glUniform4fv(m_presentGammaLocation, 1, correction);
	gGL->glBindVertexArray(m_presentVAO);
	gGL->glDrawArrays(GL_TRIANGLES, 0, 3);

	gGL->glBindVertexArray(previousVAO);
	gGL->glUseProgram(previousProgram);
	gGL->glViewport(viewport[0], viewport[1], viewport[2], viewport[3]);
	gGL->glColorMask(colorMask[0], colorMask[1], colorMask[2], colorMask[3]);
	for (int i=0; i<5; ++i) if (enabled[i]) gGL->glEnable(states[i]);
	BindTexToTMU(previousTexture, 15);
}
