// Small JavaScriptCore fixture for the UIKit reconciliation simulator tests.
// The .stx compiler is exercised separately; this keeps renderer regressions
// independent of a sibling stx checkout on CI.
(function () {
  let count = 0
  let name = ''
  let notes = ''
  let switchResult = 'Switch off'
  const switchEvents = []
  let scrollPresses = 0
  let nextMessage = 0
  let revision = 0
  let chartMode = false
  let pagerMode = false
  let overflowMode = false
  let solidMode = false
  let formMode = false
  let sheetMode = false
  let countdownMode = false
  let countdownDuration = 1800
  let sheetOuter = false
  let sheetInner = false
  let formSport = ''
  let agreementMode = false
  let agreementSolid = false
  const agreementValues = { health: false, data: false }
  const agreementChanges = { health: 0, data: 0 }
  let solidChanges = 0
  let pageIndex = 0
  let checkpointMode = false
  // The interactive row swipe (swipeReveal): HQ Habits' Remove row.
  let swipeMode = false
  let swipeOpen = false
  let swipeLog = 'closed'
  let pickerMode = globalThis.__stxNativeRoute === 'picker-retry'
  let pickerAnswers = 0
  let pickerRequest = ''
  let pickerInterruption = null
  let checkpointBackgroundArmed = false
  const checkpointName = 'craft-ui-checkpoint-recovery'
  const checkpointSession = `${Date.now()}-${Math.random()}`

  function checkpointValue(generation, source) {
    return { generation, source, payload: String(generation % 10).repeat(65536) }
  }

  function checkpointRead() {
    const value = craft.snapshots.get(checkpointName)
    if (value === null) return 'Checkpoint absent'
    if (!Number.isInteger(value.generation) || value.payload !== checkpointValue(value.generation).payload)
      return 'Checkpoint corrupt'
    return `Recovered: ${value.generation} (${value.source})`
  }

  function checkpointStatus(text) {
    mutate([{ op: 'updateNode', id: 'checkpoint-status', patch: { children: [text] } }])
  }

  function renderCheckpoint() {
    globalThis.craftNativePostMessage(JSON.stringify({
      id: `render-${++nextMessage}`, type: 'RENDER',
      payload: { document: { type: 'View', style: { padding: 16 }, children: [
        { id: 'checkpoint-status', type: 'Text', props: { key: 'checkpoint-status' }, children: [checkpointRead()] },
        { type: 'Text', props: { key: 'checkpoint-session' }, children: [checkpointSession] },
        { type: 'Button', props: { key: 'checkpoint-reset' }, events: { onPress: 'resetCheckpoint' }, children: ['Delete checkpoint'] },
        { type: 'Button', props: { key: 'checkpoint-save' }, events: { onPress: 'saveCheckpoint' }, children: ['Queue 32 saves and arm background save'] },
      ] } },
    }))
  }

  function mutate(operations) {
    const baseRevision = revision
    revision += 1
    globalThis.craftNativePostMessage(JSON.stringify({
      id: `mutation-${++nextMessage}`,
      type: 'MUTATE',
      payload: {
        version: 1,
        batchId: `mutation-${revision}`,
        baseRevision,
        revision,
        operations,
      },
    }))
  }

  function renderPager() {
    globalThis.craftNativePostMessage(JSON.stringify({
      id: `render-${++nextMessage}`,
      type: 'RENDER',
      payload: { document: { type: 'View', style: { padding: 16 }, children: [
        { id: 'pager-status', type: 'Text', props: { key: 'pager-status' }, children: ['Page 1 of 3'] },
        { id: 'native-pager', type: 'ScrollView', props: { key: 'native-pager', testID: 'native-pager', horizontal: true, pagingEnabled: true, pageIndex },
          style: { height: 240, width: '100%' }, events: { onPageSelected: 'selectPage' },
          children: Array.from({ length: 3 }, (_, index) => ({
            id: `pager-slot-${index}`, type: 'View', props: { key: `pager-slot-${index}` },
            style: { width: 37, backgroundColor: ['#dbeafe', '#dcfce7', '#fef3c7'][index] },
            children: [{ id: `pager-page-${index}`, type: 'Text', props: { key: `pager-page-${index}` }, children: [`Page ${index + 1} content`] }],
          })),
        },
        { id: 'pager-last', type: 'Button', props: { key: 'pager-last' }, events: { onPress: 'selectLastPage' }, children: ['Select last page'] },
      ] } },
    }))
  }

  function renderSwipe() {
    globalThis.craftNativePostMessage(JSON.stringify({
      id: `render-${++nextMessage}`, type: 'RENDER',
      payload: { document: { type: 'ScrollView', props: { testID: 'swipe-scroll' }, style: { flex: 1 }, children: [
        { id: 'swipe-status', type: 'Text', props: { testID: 'swipe-status' }, style: { padding: 16 }, children: [swipeLog] },
        { id: 'swipe-row', type: 'View', props: { testID: 'swipe-row' }, style: { overflow: 'hidden', height: 64 }, children: [
          { id: 'swipe-content', type: 'View', props: { testID: 'swipe-content', swipeReveal: 88, swipeOpen },
            events: { onSwipeSettle: 'swipeSettled' },
            style: { height: 64, backgroundColor: '#ffffff', paddingHorizontal: 16, justifyContent: 'center' }, children: [
              { type: 'Text', style: { color: '#111111' }, children: ['Drink water'] },
              { id: 'swipe-actions', type: 'View', props: { testID: 'swipe-actions' },
                style: { position: 'absolute', top: 0, bottom: 0, right: -88, width: 88, backgroundColor: '#ff3b30', justifyContent: 'center', alignItems: 'center' },
                children: [{ id: 'swipe-remove', type: 'Button', props: { testID: 'swipe-remove' }, events: { onPress: 'swipeRemove' }, children: ['Remove'] }] },
            ] },
        ] },
        { type: 'View', style: { height: 1400 }, children: [{ type: 'Text', children: ['Filler so the list scrolls'] }] },
      ] } },
    }))
  }

  function renderAgreement() {
    globalThis.craftNativePostMessage(JSON.stringify({
      id: `render-${++nextMessage}`, type: 'RENDER',
      payload: { document: { type: 'View', style: { padding: 16 }, children: [
        { type: 'ScrollView', props: { key: 'agreement-scroll' }, style: { height: 420 }, children: [
          { type: 'Text', props: { key: 'agreement-heading' }, children: ['Before you continue'] },
          { type: 'View', style: { height: 500 }, children: [{ type: 'Text', children: ['Read the health and data policies before confirming.'] }] },
          { type: 'View', style: { overflow: 'hidden', borderRadius: 10 }, children: [
            ...['health', 'data'].map(kind => ({ type: 'View', style: { flexDirection: 'row', alignItems: 'center', padding: 16, gap: 16 }, children: [
              { type: 'Text', style: { flex: 1 }, children: [`I accept the ${kind} policy`] },
              { id: `agree-${kind}`, type: 'Switch', props: { key: `agree-${kind}`, ios_solid: agreementSolid, value: false, accessibilityLabel: `${kind} consent` },
                events: { onValueChange: `agree-${kind}` } },
            ] })),
          ] },
          { id: 'agreement-events', type: 'Text', props: { key: 'agreement-events' }, children: ['Health: 0; Data: 0'] },
          { id: 'agreement-continue', type: 'Button', props: { key: 'agreement-continue', disabled: true }, children: ['Continue'] },
        ] },
      ] } },
    }))
  }

  function render() {
    if (chartMode) {
      globalThis.craftNativePostMessage(JSON.stringify({ id: `render-${++nextMessage}`, type: 'RENDER', payload: { document: {
        type: 'ScrollView', props: { testID: 'chart-scroll' }, style: { flex: 1 }, children: [
          { type: 'Text', style: { padding: 16, fontSize: 24 }, children: ['Native chart inspection'] },
          { type: 'Svg', props: { testID: 'native-chart', accessibilityLabel: 'HRV history', viewBox: [0, 0, 320, 224], preserveAspectRatio: 'none', inspection: { title: 'HRV', points: [
            { key: 'a', x: 0.1, y: 0.8, label: 'Nov 1', color: '#007aff', rows: [{ label: 'HRV', value: '57 ms', color: '#007aff' }] },
            { key: 'b', x: 0.9, y: 0.2, label: 'Nov 7', color: '#007aff', rows: [{ label: 'HRV', value: '61 ms', color: '#007aff' }] },
          ] } }, style: { height: 224, margin: 16 }, children: [
            { type: 'Path', props: { geometry: [0, 32, 179.2, 1, 288, 44.8], fill: 'none', stroke: '#007aff', strokeWidth: 2 } },
          ] },
          { type: 'View', style: { height: 1200 }, children: [] },
          { type: 'Text', props: { testID: 'chart-end' }, children: ['Chart end'] },
        ],
      } } }))
      return
    }

    if (overflowMode) {
      globalThis.craftNativePostMessage(JSON.stringify({
        id: `render-${++nextMessage}`, type: 'RENDER',
        payload: { document: { type: 'View', style: { flex: 1 }, children: [
          { type: 'View', style: { flex: 1, padding: 16 }, children: [
            { id: 'overflow-result', type: 'Text', props: { testID: 'overflow-result' }, children: ['Not resumed'] },
            { id: 'source-filter', type: 'SegmentedControl', props: { testID: 'library-source', value: 'all', items: [{ value: 'all', label: 'All' }, { value: 'own', label: 'Mine' }, { value: 'coach', label: 'Coach', disabled: true }] }, events: { onChange: 'changeSource' } },
            { id: 'source-result', type: 'Text', props: { testID: 'source-result' }, children: ['Source all'] },
            { type: 'Button', props: { testID: 'clip-overflow' }, events: { onPress: 'clipOverflow' }, children: ['Clip wrapper'] },
            { type: 'Button', props: { testID: 'reveal-overflow' }, events: { onPress: 'revealOverflow' }, children: ['Reveal wrapper'] },
          ] },
          { type: 'View', props: { testID: 'overflow-decoration' }, style: { position: 'absolute', top: 8, right: 8, width: 24, height: 24, backgroundColor: '#ef4444' } },
          // Component wrappers have no in-flow children. Their floating action
          // is visible outside their zero-height bounds, as in a recovery pill.
          { id: 'overflow-wrapper', type: 'View', style: { height: 0 }, children: [
            { type: 'View', children: [
              { id: 'overflow-action', type: 'TouchableOpacity', props: { testID: 'overflow-action', accessibilityLabel: 'Resume saved workout' },
                style: { position: 'absolute', bottom: 16, right: 16, width: 280, height: 64, padding: 16, backgroundColor: '#dbeafe' },
                events: { onPress: 'resumeOverflow' }, children: [{ type: 'Text', children: ['Resume saved workout'] }] },
            ] },
          ] },
        ] } },
      }))
      return
    }
    if (agreementMode) { renderAgreement(); return }
    if (swipeMode) { renderSwipe(); return }
    if (pickerMode) {
      globalThis.craftNativePostMessage(JSON.stringify({
        id: `render-${++nextMessage}`, type: 'RENDER',
        payload: { document: { type: 'View', style: { padding: 16 }, children: [
          { id: 'picker-status', type: 'Text', props: { key: 'picker-status' }, children: ['Picker ready'] },
          { type: 'Text', props: { key: 'picker-session' }, children: [checkpointSession] },
          ...['file', 'video', 'abort', 'replace', 'photo', 'library-video', 'photo-abort', 'library-video-replace'].map(mode => ({
            type: 'Button', props: { key: `picker-${mode}` }, events: { onPress: `pick-${mode}` }, children: [`Pick ${mode}`],
          })),
        ] } },
      }))
      return
    }
    if (checkpointMode) { renderCheckpoint(); return }
    if (pagerMode) { renderPager(); return }
    if (countdownMode) {
      globalThis.craftNativePostMessage(JSON.stringify({
        id: `render-${++nextMessage}`, type: 'RENDER',
        payload: { document: { type: 'View', style: { flex: 1, padding: 16, gap: 12 }, children: [
          { id: 'countdown-status', type: 'Text', props: { key: 'countdown-status', testID: 'countdown-status' }, children: [`Duration: ${countdownDuration}`] },
          {
            id: 'goal-duration',
            type: 'DatePicker',
            props: {
              key: 'goal-duration',
              testID: 'goal-duration',
              mode: 'countdown',
              display: 'wheels',
              minuteInterval: 1,
              locale: 'en',
              value: countdownDuration,
              accessibilityLabel: 'Time Goal',
            },
            style: { height: 216, width: 320 },
            events: { onChange: 'changeCountdown' },
          },
          {
            id: 'compact-date',
            type: 'DatePicker',
            props: {
              key: 'compact-date',
              testID: 'compact-date',
              mode: 'date',
              display: 'compact',
              locale: 'en',
              value: '2026-10-12',
              accessibilityLabel: 'Start Date',
            },
          },
        ] } },
      }))
      return
    }
    if (sheetMode) {
      // stx's overlays fixture: a dialog that closes on a tap outside it,
      // and a second one opened from inside it, both page sheets (#561).
      const sheet = (key, visible, close, children) => ({ id: key, type: 'Modal', props: { key, visible, animationType: 'none', presentationStyle: 'pageSheet', sheetDetents: ['medium', 'large'] }, events: { onRequestClose: close }, children })
      globalThis.craftNativePostMessage(JSON.stringify({
        id: `render-${++nextMessage}`, type: 'RENDER',
        payload: { document: { type: 'View', style: { flex: 1, padding: 16, gap: 12 }, children: [
          { id: 'sheet-status', type: 'Text', props: { key: 'sheet-status', testID: 'sheet-status' }, children: [sheetInner ? 'Both open' : sheetOuter ? 'Outer open' : 'Closed'] },
          { type: 'Button', props: { key: 'open-outer' }, events: { onPress: 'openOuter' }, children: ['Open outer'] },
          sheet('outer-sheet', sheetOuter, 'closeOuter', [
            { id: 'outer-content', type: 'Text', props: { key: 'outer-content', testID: 'outer-content' }, children: ['Outer content'] },
            { type: 'Button', props: { key: 'open-inner' }, events: { onPress: 'openInner' }, children: ['Open inner'] },
            sheet('inner-sheet', sheetInner, 'closeInner', [
              { id: 'inner-content', type: 'Text', props: { key: 'inner-content', testID: 'inner-content' }, children: ['Inner content'] },
            ]),
          ]),
        ] } },
      }))
      return
    }
    if (formMode) {
      // A form whose root is a ScrollView, as stx's forms screen is: a
      // phone held sideways with the keyboard up leaves a strip of it (#562).
      // The fields are narrow so a drag down the middle starts on the page,
      // not on a field: a slow press on the focused field can become UIKit's
      // caret drag instead of a scroll.
      const field = (key, props = {}, events) => ({ id: key, type: 'TextInput', props: { key, testID: key, placeholder: key, ...props }, style: { width: 280, height: 48 }, ...(events ? { events } : {}) })
      globalThis.craftNativePostMessage(JSON.stringify({
        id: `render-${++nextMessage}`, type: 'RENDER',
        payload: { document: { type: 'ScrollView', props: { key: 'form-scroll', testID: 'form-scroll' }, style: { flex: 1 }, children: [
          { type: 'View', style: { padding: 16, gap: 12 }, children: [
            field('form-name'),
            field('form-email', { keyboardType: 'email-address', autoCapitalize: 'none' }, { onChange: 'changeFormEmail' }),
            field('form-password', { secureTextEntry: true }),
            { id: 'form-sport', type: 'Picker', props: { key: 'form-sport', testID: 'form-sport', value: formSport, items: [{ value: 'run', label: 'Run' }, { value: 'ride', label: 'Ride' }] }, style: { width: 280 }, events: { onChange: 'changeFormSport' } },
            { id: 'form-period', type: 'SegmentedControl', props: { key: 'form-period', testID: 'form-period', value: 'week', items: [{ value: 'week', label: 'This week' }, { value: 'month', label: 'This month' }] }, style: { width: 280 } },
            ...Array.from({ length: 8 }, (_, index) => field(`form-extra-${index}`)),
            { id: 'form-end', type: 'Text', props: { key: 'form-end', testID: 'form-end' }, children: ['End of the form'] },
          ] },
        ] } },
      }))
      return
    }
    if (solidMode) {
      globalThis.craftNativePostMessage(JSON.stringify({
        id: `render-${++nextMessage}`, type: 'RENDER',
        payload: { document: { type: 'View', style: { padding: 16 }, children: [
          { type: 'ScrollView', style: { height: 120 }, children: [
            { id: 'solid-switch', type: 'Switch', props: { key: 'solid-switch', ios_solid: true, value: false, accessibilityLabel: 'Solid consent' }, events: { onValueChange: 'changeSolid' } },
            { id: 'solid-result', type: 'Text', props: { key: 'solid-result' }, children: ['Solid off: 0'] },
          ] },
          { type: 'Button', props: { key: 'disable-solid' }, events: { onPress: 'disableSolid' }, children: ['Disable switch'] },
          { type: 'Button', props: { key: 'restore-native' }, events: { onPress: 'restoreNative' }, children: ['Use UIKit switch'] },
          // Off the home menu: one more control there and XCUITest read an empty tree
          // once the keyboard was up (testMultilineTextInputTakesTyping).
          { type: 'Button', props: { key: 'open-sheets' }, events: { onPress: 'openSheets' }, children: ['Nested sheets'] },
          { type: 'Button', props: { key: 'open-countdown' }, events: { onPress: 'openCountdown' }, children: ['Countdown'] },
        ] } },
      }))
      return
    }
    globalThis.craftNativePostMessage(JSON.stringify({
      id: `render-${++nextMessage}`,
      type: 'RENDER',
      payload: {
        document: {
          type: 'View',
          style: { padding: 16 },
          children: [
            {
              type: 'ScrollView',
              props: { key: 'native-scroll' },
              style: { height: 72 },
              children: [{
                type: 'Image',
                props: {
                  key: 'native-image',
                  source: { uri: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=' },
                  accessibilityLabel: 'Native pixel',
                  accessibilityRole: 'image',
                },
                style: { width: 24, height: 24, resizeMode: 'cover' },
              }, {
                id: 'scroll-switch',
                type: 'Switch',
                props: { key: 'scroll-switch', value: false },
                events: { onValueChange: 'changeScrollSwitch' },
              }],
            },
            {
              // Rows of buttons in a short scroll view: a drag that starts on
              // a button has to scroll it, the way a page of buttons does.
              type: 'ScrollView',
              props: { key: 'button-scroll', testID: 'button-scroll' },
              style: { height: 132 },
              children: Array.from({ length: 10 }, (_, index) => ({
                id: `scroll-button-${index}`,
                type: 'Button',
                props: { key: `scroll-button-${index}`, testID: `scroll-button-${index}` },
                style: { height: 44 },
                events: { onPress: 'pressScrollButton' },
                children: [`Row ${index}`],
              })),
            },
            { id: 'scroll-presses', type: 'Text', props: { key: 'scroll-presses' }, children: [`Scroll presses: ${scrollPresses}`] },
            { id: 'count', type: 'Text', props: { key: 'count' }, children: [`Count: ${count}`] },
            { id: 'increment', type: 'Button', props: { key: 'increment' }, events: { onPress: 'increment' }, children: ['Increment'] },
            { id: 'name-input', type: 'TextInput', props: { key: 'name-input', placeholder: 'Type your name' }, events: { onChange: 'changeName' } },
            { id: 'name', type: 'Text', props: { key: 'name' }, children: [`Hello ${name}`] },
            { id: 'notes-input', type: 'TextInput', props: { key: 'notes-input', multiline: true, placeholder: 'Notes' }, style: { height: 80 }, events: { onChange: 'changeNotes' } },
            { id: 'notes', type: 'Text', props: { key: 'notes' }, children: [`Notes: ${notes}`] },
            { id: 'native-switch', type: 'Switch', props: { key: 'native-switch', value: false }, events: { onValueChange: 'changeSwitch' } },
            { id: 'switch-result', type: 'Text', props: { key: 'switch-result', accessibilityValue: switchEvents.join('|') }, children: [switchResult] },
            { id: 'open-pager', type: 'Button', props: { key: 'open-pager' }, events: { onPress: 'openPager' }, children: ['Open pager'] },
            { type: 'View', style: { flexDirection: 'row' }, children: [{ type: 'Button', props: { key: 'open-overflow' }, events: { onPress: 'openOverflow' }, children: ['Floating recovery action'] }, { type: 'Button', props: { key: 'open-chart' }, events: { onPress: 'openChart' }, children: ['Chart'] }] },
            { type: 'View', style: { flexDirection: 'row' }, children: [
              { type: 'Button', props: { key: 'open-solid' }, events: { onPress: 'openSolid' }, children: ['Solid switch'] },
              ...['native', 'solid'].map(kind => ({ type: 'Button', props: { key: `open-agreement-${kind}` }, events: { onPress: `open-agreement-${kind}` }, children: [`Agree ${kind}`] })),
            ] },
            // One row: a taller page pushed the notes input out of reach of
            // the keyboard in testMultilineTextInputTakesTyping.
            { type: 'View', style: { flexDirection: 'row' }, children: [
              { type: 'Button', props: { key: 'open-checkpoint' }, events: { onPress: 'openCheckpoint' }, children: ['Checkpoint recovery'] },
              { type: 'Button', props: { key: 'open-swipe' }, events: { onPress: 'openSwipe' }, children: ['Swipe row'] },
            ] },
            { type: 'Button', props: { key: 'open-picker' }, events: { onPress: 'openPicker' }, children: ['Document picker lifecycle'] },
            { type: 'Button', props: { key: 'open-form' }, events: { onPress: 'openForm' }, children: ['Scrolling form'] },
          ],
        },
      },
    }))
  }

  globalThis.__stxNativeBridge.onMessage(function (raw) {
    const message = JSON.parse(raw)
    if (message.type === 'APP_STATE' && message.payload.state === 'background' && pickerInterruption) {
      const interrupt = pickerInterruption
      pickerInterruption = null
      interrupt()
    }
    if (['API_RESPONSE', 'API_ERROR'].includes(message.type) && message.payload.requestId === pickerRequest) {
      pickerInterruption = null
      pickerAnswers += 1
      const result = message.type === 'API_ERROR' ? message.payload.code : JSON.stringify(message.payload.data)
      mutate([{ op: 'updateNode', id: 'picker-status', patch: { children: [`Answer ${pickerAnswers}: ${result}`] } }])
    }
    if (message.type === 'APP_STATE' && message.payload.state === 'background' && checkpointBackgroundArmed) {
      checkpointBackgroundArmed = false
      craft.snapshots.set(checkpointName, checkpointValue(33, 'background')).then(
        () => checkpointStatus(checkpointRead()),
        error => checkpointStatus(`Background save failed: ${error}`),
      )
    }
    if (message.type !== 'EVENT') return
    if (message.payload.handlerName === 'openChart') { chartMode = true; render(); return }
    if (message.payload.handlerName === 'openCountdown') {
      solidMode = false
      countdownMode = true
      countdownDuration = 1800
      render()
      return
    }
    if (message.payload.handlerName === 'changeCountdown') {
      countdownDuration = Math.round(Number(message.payload.nativeEvent.timestamp ?? 0) / 1000)
      render()
      return
    }
    if (message.payload.handlerName === 'openOverflow') { overflowMode = true; render(); return }
    if (message.payload.handlerName === 'resumeOverflow') {
      mutate([{ op: 'updateNode', id: 'overflow-result', patch: { children: ['Resumed once'] } }])
      return
    }
    if (['clipOverflow', 'revealOverflow'].includes(message.payload.handlerName)) {
      mutate([{ op: 'updateNode', id: 'overflow-wrapper', patch: { style: { overflow: message.payload.handlerName === 'clipOverflow' ? 'hidden' : 'visible' } } }])
      return
    }
    if (message.payload.handlerName === 'openSwipe') { swipeMode = true; render(); return }
    if (message.payload.handlerName === 'swipeSettled') {
      // The host already moved the row; follow it without echoing it back.
      swipeOpen = message.payload.nativeEvent.open === true
      swipeLog = swipeOpen ? 'open' : 'closed'
      render()
      return
    }
    if (message.payload.handlerName === 'swipeRemove') { swipeOpen = false; swipeLog = 'removed'; render(); return }
    if (message.payload.handlerName.startsWith('open-agreement-')) {
      agreementMode = true
      agreementSolid = message.payload.handlerName.endsWith('-solid')
      render()
      return
    }
    if (['agree-health', 'agree-data'].includes(message.payload.handlerName)) {
      const kind = message.payload.handlerName.slice(6)
      agreementValues[kind] = message.payload.nativeEvent.value === true
      agreementChanges[kind] += 1
      mutate([
        { op: 'updateNode', id: `agree-${kind}`, patch: { props: { value: agreementValues[kind] } } },
        { op: 'updateNode', id: 'agreement-events', patch: { children: [`Health: ${agreementChanges.health}; Data: ${agreementChanges.data}`] } },
        { op: 'updateNode', id: 'agreement-continue', patch: { props: { disabled: !(agreementValues.health && agreementValues.data) } } },
      ])
      return
    }
    if (message.payload.handlerName === 'openPicker') { pickerMode = true; render(); return }
    if (message.payload.handlerName.startsWith('pick-')) {
      pickerInterruption = null
      const mode = message.payload.handlerName.slice(5)
      mutate([{ op: 'updateNode', id: 'picker-status', patch: { children: [`Opening ${mode}`] } }])
      pickerRequest = `picker-request-${++nextMessage}`
      const requestId = pickerRequest
      const library = mode.includes('photo') || mode.includes('library-video')
      globalThis.craftNativePostMessage(JSON.stringify({
        id: requestId, type: 'API_REQUEST',
        payload: { version: 1, module: 'Files', method: mode.includes('photo') ? 'pickImage' : mode.includes('video') ? 'pickVideo' : 'pickFile', args: [{ source: library ? 'library' : 'files' }], untimed: true },
      }))
      if (mode.endsWith('abort') || mode.endsWith('replace')) {
        // XCTest first observes the real picker, then backgrounds the app.
        // A wall-clock timer can dismiss it before a busy accessibility server
        // takes its first snapshot. Use the public lifecycle/bridge boundary.
        pickerInterruption = () => {
          globalThis.craftNativePostMessage(JSON.stringify(mode.endsWith('replace')
            ? { type: 'NAVIGATE_REPLACE', payload: { screen: 'picker-retry' } }
            : { type: 'API_CANCEL', payload: { requestId } }))
          if (mode.endsWith('abort'))
            mutate([{ op: 'updateNode', id: 'picker-status', patch: { children: [`Aborted; answers ${pickerAnswers}`] } }])
        }
      }
      return
    }
    if (message.payload.handlerName === 'openCheckpoint') { checkpointMode = true; render(); return }
    if (message.payload.handlerName === 'resetCheckpoint') {
      checkpointBackgroundArmed = false
      craft.snapshots.set(checkpointName, null).then(
        () => checkpointStatus(checkpointRead()),
        error => checkpointStatus(`Delete failed: ${error}`),
      )
    }
    if (message.payload.handlerName === 'saveCheckpoint') {
      checkpointStatus('Saving checkpoints')
      const completed = []
      Promise.all(Array.from({ length: 32 }, (_, index) => {
        const generation = index + 1
        return craft.snapshots.set(checkpointName, checkpointValue(generation, 'burst')).then(() => completed.push(generation))
      })).then(() => {
        if (!completed.every((generation, index) => generation === index + 1)) {
          checkpointStatus('Completion order mismatch')
          return
        }
        checkpointBackgroundArmed = true
        checkpointStatus(checkpointRead())
      }, error => checkpointStatus(`Save failed: ${error}`))
    }
    if (message.payload.handlerName === 'openSolid') { solidMode = true; render(); return }
    if (message.payload.handlerName === 'changeSolid') {
      const value = message.payload.nativeEvent.value
      solidChanges += 1
      mutate([
        { op: 'updateNode', id: 'solid-switch', patch: { props: { value } } },
        { op: 'updateNode', id: 'solid-result', patch: { children: [`Solid ${value ? 'on' : 'off'}: ${solidChanges}`] } },
      ])
    }
    if (message.payload.handlerName === 'disableSolid') {
      mutate([{ op: 'updateNode', id: 'solid-switch', patch: { props: { disabled: true } } }])
    }
    if (message.payload.handlerName === 'restoreNative') {
      mutate([{ op: 'updateNode', id: 'solid-switch', patch: { props: { ios_solid: false, disabled: false } } }])
    }
    if (message.payload.handlerName === 'openPager') { pagerMode = true; render(); return }
    if (message.payload.handlerName === 'openForm') { formMode = true; render(); return }
    if (message.payload.handlerName === 'openSheets') { solidMode = false; sheetMode = true; render(); return }
    if (message.payload.handlerName === 'openOuter') { sheetOuter = true; render(); return }
    if (message.payload.handlerName === 'openInner') { sheetInner = true; render(); return }
    if (message.payload.handlerName === 'closeInner') { sheetInner = false; render(); return }
    if (message.payload.handlerName === 'closeOuter') { sheetOuter = false; sheetInner = false; render(); return }
    if (message.payload.handlerName === 'selectPage') {
      const page = message.payload.nativeEvent
      pageIndex = page.index
      mutate([
        { op: 'updateNode', id: 'native-pager', patch: { props: { pageIndex } } },
        { op: 'updateNode', id: 'pager-status', patch: { children: [`Page ${page.index + 1} of ${page.count}`] } },
      ])
    }
    if (message.payload.handlerName === 'selectLastPage') {
      mutate([{ op: 'updateNode', id: 'native-pager', patch: { props: { pageIndex: 2 } } }])
    }
    if (message.payload.handlerName === 'increment') {
      count += 1
      mutate([{ op: 'updateNode', id: 'count', patch: { children: [`Count: ${count}`] } }])
    }
    if (message.payload.handlerName === 'pressScrollButton') {
      scrollPresses += 1
      mutate([{ op: 'updateNode', id: 'scroll-presses', patch: { children: [`Scroll presses: ${scrollPresses}`] } }])
    }
    if (message.payload.handlerName === 'changeNotes') {
      notes = message.payload.nativeEvent.text
      mutate([{ op: 'updateNode', id: 'notes', patch: { children: [`Notes: ${notes}`] } }])
    }
    if (message.payload.handlerName === 'changeFormSport') {
      formSport = String(message.payload.nativeEvent.value ?? '')
      mutate([
        { op: 'updateNode', id: 'form-sport', patch: { props: { value: formSport } } },
        { op: 'updateNode', id: 'form-end', patch: { children: [`End of the form: ${formSport}`] } },
      ])
    }
    if (message.payload.handlerName === 'changeFormEmail') {
      // The form's last line follows what is typed, as stx's summary does.
      mutate([{ op: 'updateNode', id: 'form-end', patch: { children: [`End of the form: ${message.payload.nativeEvent.text}`] } }])
    }
    if (message.payload.handlerName === 'changeName') {
      name = message.payload.nativeEvent.text
      mutate([{ op: 'updateNode', id: 'name', patch: { children: [`Hello ${name}`] } }])
    }
    if (message.payload.handlerName === 'changeSource') {
      const value = message.payload.nativeEvent.value
      mutate([
        { op: 'updateNode', id: 'source-filter', patch: { props: { value } } },
        { op: 'updateNode', id: 'source-result', patch: { children: [`Source ${value}`] } },
      ])
    }
    if (message.payload.handlerName === 'changeSwitch' || message.payload.handlerName === 'changeScrollSwitch') {
      const value = message.payload.nativeEvent.value
      const id = message.payload.handlerName === 'changeSwitch' ? 'native-switch' : 'scroll-switch'
      switchResult = value ? 'Switch on' : 'Switch off'
      // Expose every delivered value without moving the control's tap target.
      // A final label alone cannot distinguish a missing event from duplicates.
      switchEvents.push(`${id}:${value}`)
      // Echo the controlled value through the same mutation as a bound signal,
      // while UIKit is still animating the physical tap.
      mutate([
        { op: 'updateNode', id, patch: { props: { value } } },
        { op: 'updateNode', id: 'switch-result', patch: { props: { accessibilityValue: switchEvents.join('|') }, children: [switchResult] } },
      ])
    }
  })
  render()
})()
