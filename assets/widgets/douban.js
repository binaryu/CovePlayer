const WidgetMetadata = {
  id: 'cove.builtin.douban', title: '豆瓣',
  modules: [
    ['豆瓣热门电影', 'movie_hot_gaia'], ['近期热门剧集', 'tv_hot'],
    ['一周口碑电影', 'movie_weekly_best'], ['豆瓣电影 Top 250', 'movie_top250']
  ].map(([title, collection]) => ({title, functionName: 'ranking', params: [
    {name: 'collection', type: 'constant', value: collection},
    {name: 'start', type: 'offset'}, {name: 'count', type: 'count'}
  ]}))
}

async function ranking({collection, start, count}) {
  const response = await Widget.http.get(`https://m.douban.com/rexxar/api/v2/subject_collection/${encodeURIComponent(collection)}/items`, {
    params: {start, count}, headers: {Referer: 'https://m.douban.com/'}
  })
  return response.data.subject_collection_items.map(item => ({
    doubanId: item.id, title: item.title, mediaType: item.type || (collection === 'tv_hot' ? 'tv' : 'movie'),
    posterUrl: item.cover?.url || item.pic?.large, rating: item.rating?.value,
    year: item.year || item.card_subtitle?.match(/\b\d{4}\b/)?.[0], description: item.card_subtitle
  }))
}
