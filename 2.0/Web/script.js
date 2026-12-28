(() => {
  const $ = id => document.getElementById(id);
  const tr = (key, params) => t(`aiDemo.${key}`, params);
  const session = crypto.getRandomValues(new Uint32Array(1))[0].toString(16).padStart(8, '0');
  const modeDocs = { Cascade: '140390', S2S: '140332' };
  const agentStates = [null, ['listening', 'agentListening'], ['thinking', 'agentThinking'], ['speaking', 'agentSpeaking'],
    ['interrupted', 'agentInterrupted'], ['finished', 'agentFinished']];
  const state = {
    config: {}, mode: 'Cascade', tab: 'create', rtc: null, room: null, audio: false, mic: false,
    denoise: false, skipDenoise: false, prepared: false, connected: false, camera: false,
    captions: true, preview: false, task: null, requestId: '', resume: null, agent: 0, busy: false, action: null, notice: null,
    stepNotice: null, hasConnected: false, flowComplete: false,
    disconnecting: null, cameraMissing: false, captionsByRound: new Map(), anonymous: { asrSubtitle: 0, llmSubtitle: 0 },
  };
  const supportsVision = window.isSecureContext && !!navigator.mediaDevices?.getUserMedia
    && typeof VideoFrame !== 'undefined' && typeof Worker !== 'undefined' && typeof OffscreenCanvas !== 'undefined';
  const taskIdInput = $('delete-id');
  const taskIdError = $('delete-error');
  const steps = [...document.querySelectorAll('.step')];
  const stepActions = ['enter', 'audio', 'plugin', 'create', 'end'];
  let previewText;

  function fail(key) {
    const error = new Error(key);
    error.demoKey = key;
    return error;
  }

  function displayError(error) {
    if (error.demoKey) {
      return tr(error.demoKey);
    }
    const code = error.code || error.name;
    const key = translations[getLang()]?.[`aiDemo.${code}`] || translations.en[`aiDemo.${code}`] ? code
      : /^(AuthFailure|UnauthorizedOperation|InvalidCredential)/.test(code) ? 'cloudAuthFailed'
        : /^(InvalidParameter|MissingParameter|UnsupportedOperation|FailedOperation)/.test(code) ? 'cloudParamsFailed'
          : 'actionFailed';
    const label = key === code || !code ? tr(key) : `${tr(key)} (${code})`;
    const message = error.message && error.message !== String(code) ? error.message : '';
    const requestId = error.requestId ? `RequestId: ${error.requestId}` : '';
    return [label, message, requestId].filter(Boolean).join(' · ');
  }

  function notice(key, tone = 'info', error) {
    state.notice = { key, tone, error };
  }

  function setStepNotice(action, key, tone = 'error', error) {
    state.stepNotice = { action, key, tone, error };
    state.notice = null;
  }

  function configIssues(mode) {
    return [...(state.config.issues || []), ...(mode === 'Cascade' ? state.config.cascadeIssues || [] : [])];
  }

  function checkConfig(mode) {
    const issue = configIssues(mode).find(issue => mode || issue !== 'ConfigAppKey');
    if (issue) throw fail(issue);
    if (!state.config.previews) throw fail('serviceUnavailable');
  }

  function renderConfig() {
    const issues = configIssues(state.mode);
    const ready = !!state.config.previews && issues.length === 0;
    $('credential-status').textContent = tr(ready ? 'configured' : state.config.previews || issues.length ? 'notConfigured' : 'configChecking');
    $('credential-status').dataset.tone = ready ? 'ready' : '';
    $('config-app-id').textContent = state.config.sdkAppId ?? '—';
    $('config-region').textContent = state.config.region ?? '—';
    const list = $('config-issues');
    list.replaceChildren(...issues.map(issue => {
      const item = document.createElement('li');
      item.textContent = tr(issue);
      return item;
    }));
    list.hidden = !issues.length;
  }

  function setTaskIdError(invalid) {
    taskIdInput.toggleAttribute('aria-invalid', invalid);
    if (invalid) taskIdInput.setAttribute('aria-invalid', 'true');
    taskIdError.hidden = !invalid;
    taskIdError.textContent = invalid ? tr('fieldTaskId') : '';
  }

  function deletePayload() {
    return { SdkAppId: state.task?.sdkAppId ?? state.config.sdkAppId ?? null, TaskId: state.task?.id || taskIdInput.value.trim() };
  }

  function renderJson() {
    const body = state.tab === 'create' ? state.config.previews?.[state.mode] : deletePayload();
    if (!body) {
      previewText = '';
      $('request-json').textContent = tr('previewUnavailable');
      $('copy-request').disabled = true;
      return;
    }
    previewText = JSON.stringify(body, null, 2);
    const json = document.createDocumentFragment();
    const tokens = /("(?:[^"\\]|\\.)*")([ \t]*:)?|\b(true|false|null|\d+(?:\.\d+)?)\b/g;
    let position = 0;
    for (const match of previewText.matchAll(tokens)) {
      json.append(previewText.slice(position, match.index));
      const token = document.createElement('span');
      token.className = match[2] ? 'json-key' : match[1] ? 'json-string' : 'json-literal';
      token.textContent = match[0];
      json.append(token);
      position = match.index + match[0].length;
    }
    json.append(previewText.slice(position));
    $('request-json').replaceChildren(json);
    $('copy-request').disabled = false;
  }

  function renderVision() {
    const configured = state.mode === 'Cascade';
    $('camera-panel').hidden = !configured;
    $('cam-toggle').hidden = !configured;
    $('camera-view').hidden = !state.camera;
    let key = 'visionReady';
    if (state.camera) key = 'visionOn';
    else if (!state.preview && !supportsVision) key = 'visionUnsupported';
    else if (!state.preview && state.cameraMissing) key = 'visionNoCamera';
    $('vision-label').textContent = tr(key);
    $('vision-status').hidden = state.camera;
    $('cam-toggle').disabled = state.busy || !!state.disconnecting || (!state.camera && (!state.connected || !configured || (!supportsVision && !state.preview)));
    $('cam-toggle').setAttribute('aria-pressed', state.camera);
    $('cam-toggle').title = tr(configured ? key : 'visionOff');
  }

  function renderCaptions() {
    const captions = $('captions');
    const previousScroll = captions.scrollTop;
    const followLatest = captions.scrollHeight - captions.clientHeight - previousScroll < 20;
    const lines = state.preview ? [
      { role: 'assistant', text: tr('sampleGreeting') },
      { role: 'user', text: tr('sampleUser') },
      { role: 'assistant', text: tr(state.mode === 'S2S' ? 'sampleCompanion' : 'sampleAssistant') },
    ] : [...state.captionsByRound.values()];
    const rows = lines.map(({ role, text }) => {
      const line = document.createElement('p');
      line.className = 'caption';
      line.dataset.role = role;
      const name = document.createElement('span');
      name.className = 'caption-speaker';
      name.textContent = `${tr(role === 'user' ? 'you' : state.mode === 'S2S' ? 'companion' : 'assistant')}: `;
      line.append(name, text);
      return line;
    });
    captions.replaceChildren(...rows);
    $('caption-empty').hidden = lines.length > 0;
    captions.scrollTop = followLatest ? captions.scrollHeight : previousScroll;
  }

  function renderAgent(isConnecting) {
    const [status, label] = state.connected ? agentStates[state.agent] || agentStates[1]
      : isConnecting ? ['connecting', 'connecting'] : ['waiting', 'agentWaiting'];
    const text = tr(label);
    $('avatar').dataset.state = status;
    if ($('agent-status').textContent !== text) $('agent-status').textContent = text;
    $('preview-next-state').hidden = !state.preview;
    $('preview-next-state').disabled = state.busy;
  }

  function renderStepNotices() {
    for (const action of stepActions) {
      const item = state.stepNotice?.action === action ? state.stepNotice : null;
      const element = $(`${action}-notice`);
      element.hidden = !item;
      if (!item) continue;
      element.dataset.tone = item.tone;
      const detail = [item.key && tr(item.key), item.error && displayError(item.error)].filter(Boolean).join(' · ');
      const separator = getLang() === 'zh' ? '：' : ': ';
      element.textContent = item.tone === 'error' ? `${tr(`${action}Failed`)}${separator}${detail}` : detail;
    }
  }

  function render() {
    const hasAudio = state.audio && (state.denoise || state.skipDenoise);
    const isDeleting = !state.room && (state.task || state.tab === 'delete');
    const active = state.preview || state.connected || isDeleting ? 5 : !state.room ? 1 : !hasAudio ? 2 : !state.prepared ? 3 : 4;
    let completed = 0;
    if (state.preview) completed = 4;
    else if (state.flowComplete && !isDeleting) completed = steps.length;
    else if (state.room) completed = active - 1;
    else if (state.task) completed = state.hasConnected ? 4 : 3;
    $('step-count').textContent = `${completed} / ${steps.length}`;
    renderConfig();
    for (const [i, step] of steps.entries()) {
      const stepState = i < completed ? 'complete' : i + 1 === active ? 'current' : 'waiting';
      step.dataset.state = stepState;
      if (stepState === 'current') step.setAttribute('aria-current', 'step');
      else step.removeAttribute('aria-current');
      step.querySelector('.step-state').textContent = tr(stepState);
    }
    $('conversation-settings').disabled = state.busy || state.preview || !!state.room || !!state.task;
    $('cascade-settings').hidden = state.mode !== 'Cascade';
    $('s2s-settings').hidden = state.mode !== 'S2S';
    $('mode-docs').href = `https://cloud.tencent.com/document/product/647/${modeDocs[state.mode]}`;
    $('agent-title').textContent = tr(state.mode === 'S2S' ? 'companion' : 'assistant');
    const startDisabled = state.busy || state.preview || state.connected || !!state.disconnecting
      || (!state.room && state.task) || !state.config.previews || configIssues(state.mode).length > 0;
    $('call').disabled = startDisabled;
    $('call').hidden = state.connected || state.preview;
    $('call').querySelector('span').textContent = tr(state.busy ? 'connecting' : 'startConversation');
    $('phone-controls').hidden = !state.connected && !state.preview;
    $('enter').disabled = state.busy || active !== 1 || !!state.task || !state.config.previews || configIssues(state.mode).length > 0;
    $('audio').disabled = state.busy || active !== 2;
    $('plugin').disabled = state.busy || active !== 3;
    $('create').disabled = state.busy || !!state.disconnecting || !state.room || active !== 4 || (!state.task && !state.mic);
    $('create').textContent = tr(state.task ? 'retryConnection' : 'createButton');
    $('preview-mode').disabled = state.busy || !!state.room || !!state.task;
    $('preview-mode').textContent = tr(state.preview ? 'exitPreview' : 'tryPreview');
    $('end').disabled = state.busy || !(state.room || state.task || state.preview || state.tab === 'delete');
    $('end').textContent = tr(state.preview ? 'exitPreview' : state.task && !state.room ? 'retryDelete' : isDeleting ? 'deleteTask' : 'end');
    $('hangup').disabled = state.busy || !(state.connected || state.task);
    $('mic-toggle').disabled = state.busy || !(state.audio || state.preview);
    $('mic-toggle').setAttribute('aria-pressed', state.mic);
    $('mic-label').textContent = tr(state.mic ? 'micOn' : 'micOff');
    $('captions-toggle').setAttribute('aria-pressed', state.captions);
    $('subtitle-area').hidden = !state.captions;
    $('resume').hidden = !state.resume;
    $('resume').disabled = state.busy;
    $('connection').dataset.tone = state.connected ? 'active' : '';
    $('connection').textContent = tr(state.preview ? 'preview' : state.connected ? 'connected' : 'offline');
    renderAgent(state.action === 'create');
    const status = state.preview ? 'previewHint' : state.busy ? 'working' : state.connected ? 'connected' : state.task ? 'taskPending'
      : state.flowComplete && !isDeleting ? 'ended' : state.skipDenoise ? 'denoiseSkipped'
        : state.room ? 'inRoom' : isDeleting ? 'deleteTask' : 'idle';
    $('flow-status').textContent = tr(status);
    $('task-result').textContent = state.task?.id || '—';
    $('request-result').textContent = state.requestId || '—';
    $('delete-field').hidden = state.tab !== 'delete';
    $('delete-id').disabled = state.busy || !!state.task || state.preview;
    if (state.task) $('delete-id').value = state.task.id;
    $('create-tab').setAttribute('aria-pressed', state.tab === 'create');
    $('delete-tab').setAttribute('aria-pressed', state.tab === 'delete');
    $('notice').hidden = !state.notice;
    if (state.notice) {
      const { key, tone, error } = state.notice;
      $('notice').dataset.tone = tone;
      $('notice').textContent = [key && tr(key), error && displayError(error)].filter(Boolean).join(' · ');
    }
    renderStepNotices();
    renderVision();
    renderJson();
  }

  async function api(action, body) {
    let response;
    let data;
    try {
      response = await fetch(`/api/${action}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
      data = await response.json();
    } catch {
      throw fail('serviceUnavailable');
    }
    if (!response.ok) throw Object.assign(new Error(data.code), { code: data.code, requestId: data.requestId });
    return data;
  }

  async function startConversation() {
    for (const action of ['enter', 'audio', 'plugin', 'create']) {
      if ((action === 'enter' && state.room) || (action === 'audio' && (state.denoise || state.skipDenoise))
        || (action === 'plugin' && state.prepared) || (action === 'create' && state.connected)) continue;
      state.action = action;
      try {
        await actions[action]();
      } catch (error) {
        error.stepAction = action;
        throw error;
      }
    }
  }

  async function run(action) {
    if (state.busy) return;
    const wasPreview = state.preview;
    state.busy = true;
    state.action = action;
    state.notice = null;
    state.stepNotice = null;
    render();
    try {
      await actions[action]();
    } catch (error) {
      if (error.requestId) state.requestId = error.requestId;
      const stepAction = error.stepAction || action;
      if (stepActions.includes(stepAction)) setStepNotice(stepAction, error.noticeKey || null, 'error', error);
      else notice(null, 'error', error);
    } finally {
      state.busy = false;
      state.action = null;
      render();
      if (action === 'preview-mode' && !wasPreview && state.preview) {
        $('conversation-preview').scrollIntoView({ block: 'nearest' });
      }
      if (state.focusTaskId) {
        taskIdInput.focus();
        state.focusTaskId = false;
      }
    }
  }

  function onConversation({ type, robotId, payload }) {
    if (!state.task || state.task.robotId !== robotId || !payload || state.disconnecting) return;
    if (type === 'agentState') {
      state.agent = payload.state?.code || 1;
      render();
      return;
    }
    if (type !== 'asrSubtitle' && type !== 'llmSubtitle') return;
    const key = `${type}:${payload.roundid ?? `anonymous-${state.anonymous[type]}`}`;
    const previous = state.captionsByRound.get(key)?.text || '';
    if (type === 'asrSubtitle' && payload.text) state.captionsByRound.set(key, { role: 'user', text: payload.text });
    if (type === 'llmSubtitle' && payload.text) state.captionsByRound.set(key, { role: 'assistant', text: previous + payload.text });
    if (payload.end && payload.roundid == null) state.anonymous[type] += 1;
    if (state.captionsByRound.size > 60) state.captionsByRound.delete(state.captionsByRound.keys().next().value);
    renderCaptions();
  }

  async function enterRoom() {
    checkConfig(state.mode);
    if (typeof TRTC === 'undefined' || typeof AIConversation === 'undefined' || !TRTC.EVENT.AI_CONVERSATION_MESSAGE) throw fail('sdkUnavailable');
    const { sdkAppId, roomId, userId, userSig } = await api('sign', { session, mode: state.mode });
    if (sdkAppId !== state.config.sdkAppId) throw fail('configChanged');
    const rtc = TRTC.create({ plugins: [AIConversation], assetsPath: `${location.origin}/sdk/assets` });
    rtc.on(TRTC.EVENT.AI_CONVERSATION_MESSAGE, onConversation);
    rtc.on(TRTC.EVENT.REMOTE_USER_EXIT, ({ userId: remoteId }) => {
      if (state.rtc !== rtc || !state.connected || state.task?.robotId !== remoteId) return;
      state.connected = false;
      state.agent = 0;
      state.resume = null;
      state.disconnecting = stopBot(rtc, remoteId).finally(() => {
        state.disconnecting = null;
        render();
      });
      notice('botLeft', 'error');
      render();
    });
    rtc.on(TRTC.EVENT.AUTOPLAY_FAILED, ({ resume }) => { state.resume = resume; render(); });
    try {
      await rtc.enterRoom({ sdkAppId, userId, userSig, strRoomId: roomId });
    } catch (error) {
      rtc.destroy();
      throw error;
    }
    state.rtc = rtc;
    state.room = { sdkAppId, userId, userSig };
    state.hasConnected = false;
    state.flowComplete = false;
  }

  async function detectCamera() {
    if (!supportsVision || state.preview || state.mode !== 'Cascade') return;
    try {
      const devices = await navigator.mediaDevices.enumerateDevices();
      state.cameraMissing = !devices.some(device => device.kind === 'videoinput');
    } catch {
      state.cameraMissing = false;
    }
  }

  async function startAudio() {
    if (!state.audio) {
      await state.rtc.startLocalAudio();
      state.audio = true;
      state.mic = true;
    }
    const { sdkAppId, userId, userSig } = state.room;
    try {
      await state.rtc.startPlugin('AIDenoiser', { sdkAppId, userId, userSig, mode: 1 });
      state.denoise = true;
    } catch {
      state.skipDenoise = true;
      setStepNotice('audio', 'denoiseFailed', 'info');
    }
  }

  async function createTask() {
    if (!state.task) {
      const { sdkAppId } = state.room;
      const result = await api('create', { session, mode: state.mode, sdkAppId });
      if (!result.TaskId) throw fail('MissingTaskId');
      state.task = { id: result.TaskId, sdkAppId, robotId: state.config.previews[state.mode].AgentConfig.UserId };
      state.requestId = result.RequestId || '';
    }
    render();
    try {
      await state.rtc.startPlugin('AIConversation', { robotId: state.task.robotId });
      state.connected = true;
      state.hasConnected = true;
      state.agent ||= 1;
      await detectCamera();
    } catch (error) {
      error.noticeKey = 'connectFailed';
      throw error;
    }
  }

  async function stopBot(rtc, robotId) {
    await rtc.stopPlugin('AIConversation', { robotId }).catch(() => {});
    if (state.camera) {
      await rtc.stopLocalVideo().then(() => {
        state.camera = false;
        $('camera-view').replaceChildren();
      }).catch(() => {});
    }
  }

  async function releaseRoom() {
    const rtc = state.rtc;
    if (!rtc) return;
    state.connected = false;
    if (state.disconnecting) await state.disconnecting;
    else if (state.prepared && state.task) await stopBot(rtc, state.task.robotId);
    if (state.denoise) await rtc.stopPlugin('AIDenoiser', {}).catch(() => {});
    if (state.audio) await rtc.stopLocalAudio().catch(() => {});
    try {
      await rtc.exitRoom();
    } finally {
      rtc.destroy();
      Object.assign(state, { rtc: null, room: null, audio: false, mic: false, denoise: false,
        skipDenoise: false, prepared: false, connected: false, agent: 0, camera: false, resume: null, stepNotice: null });
      $('camera-view').replaceChildren();
      state.captionsByRound.clear();
      state.anonymous = { asrSubtitle: 0, llmSubtitle: 0 };
      renderCaptions();
    }
  }

  async function endTask() {
    if (state.preview) return togglePreview();
    const { TaskId: taskId, SdkAppId: sdkAppId } = state.task || state.tab === 'delete' ? deletePayload() : {};
    if (!taskId && !state.room) {
      setTaskIdError(true);
      state.focusTaskId = true;
      return;
    }
    let stopError;
    try {
      await releaseRoom();
    } catch (error) {
      stopError = error;
      state.hasConnected = false;
    }
    if (taskId) {
      try {
        checkConfig();
        const result = await api('delete', { taskId, sdkAppId });
        state.requestId = result.RequestId || '';
        state.task = null;
        taskIdInput.value = '';
        setTaskIdError(false);
      } catch (error) {
        setStepNotice('end', 'deleteFailed', 'error', error);
        if (error.requestId) state.requestId = error.requestId;
        return;
      }
    }
    if (stopError) throw stopError;
    state.flowComplete ||= state.hasConnected;
    state.hasConnected = false;
    if (taskId) state.tab = 'create';
    notice('ended');
  }

  async function toggleMic() {
    if (!state.preview) await state.rtc.updateLocalAudio({ mute: state.mic });
    state.mic = !state.mic;
  }

  async function toggleCamera() {
    if (state.preview) {
      $('camera-view').textContent = state.camera ? '' : tr('sampleCamera');
    } else if (state.camera) {
      await state.rtc.stopLocalVideo();
    } else {
      await state.rtc.startLocalVideo({ view: $('camera-view'), publish: true });
    }
    state.camera = !state.camera;
    if (!state.camera) $('camera-view').replaceChildren();
  }

  function togglePreview() {
    state.preview = !state.preview;
    Object.assign(state, { connected: state.preview, mic: state.preview, camera: false, agent: state.preview ? 3 : 0 });
    $('camera-view').replaceChildren();
    renderCaptions();
  }

  const actions = {
    call: startConversation,
    enter: enterRoom, audio: startAudio,
    plugin: () => { state.prepared = true; state.captionsByRound.clear(); renderCaptions(); }, create: createTask,
    end: endTask, hangup: endTask, 'mic-toggle': toggleMic, 'cam-toggle': toggleCamera, 'preview-mode': togglePreview,
    resume: async () => { await state.resume?.(); state.resume = null; },
    'copy-request': async () => { await navigator.clipboard.writeText(previewText); notice('copied'); },
  };
  for (const id of Object.keys(actions)) $(id).addEventListener('click', () => run(id));
  $('preview-next-state').addEventListener('click', () => {
    if (!state.preview) return;
    state.agent = state.agent % (agentStates.length - 1) + 1;
    renderAgent(false);
  });
  for (const tab of ['create', 'delete']) $(`${tab}-tab`).addEventListener('click', () => { state.tab = tab; render(); });
  $('conversation-settings').addEventListener('change', (event) => {
    state.mode = event.target.value;
    state.tab = 'create';
    state.flowComplete = false;
    state.requestId = '';
    state.notice = null;
    state.stepNotice = null;
    render();
  });
  taskIdInput.addEventListener('input', () => {
    if (taskIdInput.value.trim()) setTaskIdError(false);
    render();
  });
  $('captions-toggle').addEventListener('click', () => {
    state.captions = !state.captions;
    render();
    if (state.captions) $('captions').scrollTop = $('captions').scrollHeight;
  });

  function localize() {
    document.documentElement.lang = getLang() === 'zh' ? 'zh-CN' : 'en';
    document.title = `${tr('title')} · Tencent RTC`;
    applyI18n();
    $('change-language').textContent = getLang() === 'zh' ? 'English' : '中文';
    setTaskIdError(!taskIdError.hidden);
    renderCaptions();
    if (state.preview && state.camera) $('camera-view').textContent = tr('sampleCamera');
    render();
  }

  $('change-language').addEventListener('click', () => {
    toggleLang();
    localize();
  });
  localize();
  fetch(`/api/status?session=${session}`, { signal: AbortSignal.timeout(5000) }).then((response) => {
    if (!response.ok) throw fail('serviceUnavailable');
    return response.json();
  }).then((config) => {
    if (!config.previews) throw fail('serviceUnavailable');
    state.config = config;
    render();
  }).catch(() => {
    state.config = { issues: ['serviceUnavailable'] };
    render();
  });
})();
