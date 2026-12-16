const WidgetMetadata = {
  id: 'cove.builtin.tmdb', title: 'TMDB',
  modules: [
    {title: '本周趋势', functionName: 'trending'},
    {title: '正在热映', functionName: 'cinema'},
    {title: '热门电影', functionName: 'movies'},
    {title: '热门剧集', functionName: 'series'}
  ].map(module => ({...module, params: [{name: 'offset', type: 'offset'}, {name: 'count', type: 'count'}]}))
}

async function discover(path, {offset, count}, kind) {
  const pageSize = 20
  const first = Math.floor(offset / pageSize) + 1
  const last = Math.min(500, Math.ceil((offset + count) / pageSize))
  const rows = []
  for (let page = first; page <= last; page++) {
    const response = await Widget.tmdb.get(path, {params: {page}})
    rows.push(...response.results)
    if (page >= response.total_pages) break
  }
  const start = offset % pageSize
  return rows.slice(start, start + count).filter(item => item.media_type !== 'person').map(item => ({
    tmdbId: item.id, title: item.title || item.name, mediaType: kind || item.media_type,
    overview: item.overview, releaseDate: item.release_date || item.first_air_date,
    posterPath: item.poster_path, backdropPath: item.backdrop_path, rating: item.vote_average
  }))
}

function trending(params) { return discover('trending/all/week', params) }
function cinema(params) { return discover('movie/now_playing', params, 'movie') }
function movies(params) { return discover('movie/popular', params, 'movie') }
function series(params) { return discover('tv/popular', params, 'tv') }
