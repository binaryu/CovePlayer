const WidgetMetadata = {
  id: 'cove.builtin.bangumi', title: 'Bangumi',
  modules: [
    {title: '每日放送', functionName: 'calendar', params: [{name: 'day', title: '放送日', type: 'enumeration', value: 0,
      enumOptions: ['今天', '周一', '周二', '周三', '周四', '周五', '周六', '周日'].map((title, value) => ({title, value}))}]},
    {title: '动画排行榜', functionName: 'ranking', params: [{name: 'offset', type: 'offset'}, {name: 'limit', type: 'count'}]}
  ]
}

const headers = {'User-Agent': 'CovePlayer/1.0 (Android; Bangumi discovery)'}
function anime(item) {
  return {bangumiId: item.id, title: item.name_cn || item.name, mediaType: 'tv',
    posterUrl: item.images?.large || item.images?.common, rating: item.rating?.score,
    releaseDate: item.date || item.air_date, description: item.summary}
}

async function calendar({day}) {
  const response = await Widget.http.get('https://api.bgm.tv/calendar', {headers})
  const weekday = Number(day) || new Date().getDay() || 7
  return response.data.find(group => group.weekday.id === weekday).items.map(anime)
}

async function ranking({offset, limit}) {
  const response = await Widget.http.post('https://api.bgm.tv/v0/search/subjects',
    {keyword: '', sort: 'rank', filter: {type: [2], nsfw: false}}, {headers, params: {offset, limit}})
  return response.data.data.map(anime)
}
