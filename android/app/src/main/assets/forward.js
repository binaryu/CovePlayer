async function runWidget(input) {
  const job = JSON.parse(input)
  const pending = new Map()
  let serial = 0
  window.coveReply = (id, ok, text) => {
    const task = pending.get(id)
    pending.delete(id)
    if (task) ok ? task.resolve(JSON.parse(text)) : task.reject(new Error(text))
  }
  const request = options => new Promise((resolve, reject) => {
    pending.set(++serial, {resolve, reject})
    CoveBridge.send(serial, JSON.stringify(options))
  })
  const values = new Map(Object.entries(job.storage || {}))
  const storage = {
    get: (key, fallback) => values.has(key) ? values.get(key) : fallback,
    set: (key, value) => values.set(key, value),
    remove: key => values.delete(key), clear: () => values.clear(),
    getAsync: async (...args) => storage.get(...args),
    setAsync: async (...args) => { storage.set(...args) },
    removeAsync: async key => storage.remove(key)
  }
  const http = {
    request,
    get: (url, options) => request({...options, url, method:'GET'}),
    post: (url, data, options) => request({...options, url, data, method:'POST'}),
    put: (url, data, options) => request({...options, url, data, method:'PUT'}),
    delete: (url, options) => request({...options, url, method:'DELETE'})
  }
  window.Widget = {
    http, storage,
    tmdb: {get: (path, options) => request({tmdb:path, params:options?.params})},
    dom: {
      parse: html => new DOMParser().parseFromString(html, 'text/html'),
      select: (node, selector) => Array.from(node.querySelectorAll(selector)),
      selectFirst: (node, selector) => node.querySelector(selector),
      text: node => node?.textContent?.trim() || '', html: node => node?.innerHTML || '',
      attr: (node, name) => node?.getAttribute(name) || '', remove: node => node?.remove()
    }
  }
  window.fetch = async (url, options) => {
    const response = await request({...options, url:String(url)})
    return new Response(response.body, {status:response.status, headers:response.headers})
  }
  try {
    const read = new Function(job.script + '\n;return [WidgetMetadata, name => eval(name)]')
    const [metadata, lookup] = read()
    let data = metadata
    if (job.fn) {
      if (!/^[a-zA-Z_$][\w$]*(\.[a-zA-Z_$][\w$]*)*$/.test(job.fn) ||
          !metadata.modules.some(module => module.functionName === job.fn)) throw Error('组件未声明该模块')
      data = await lookup(job.fn)(job.params)
    }
    CoveBridge.send(0, JSON.stringify({data, storage:Object.fromEntries(values)}))
  } catch (error) {
    CoveBridge.send(0, JSON.stringify({error:String(error.message || error).slice(0, 160)}))
  }
}
