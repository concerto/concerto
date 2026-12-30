require "net/http"
require "json"

class UpdateChecker
  GITHUB_REPO = "concerto/concerto"
  CACHE_KEY = "update_checker/latest_release"
  CACHE_TTL = 24.hours
  HTTP_OPEN_TIMEOUT = 5
  HTTP_READ_TIMEOUT = 10

  def self.latest_release
    Rails.cache.fetch(CACHE_KEY, expires_in: CACHE_TTL) { fetch_from_github }
  end

  def self.cached_latest_release
    Rails.cache.read(CACHE_KEY)
  end

  def self.update_available?(release = latest_release)
    return false unless release

    Gem::Version.new(release[:tag]) > Gem::Version.new(APP_VERSION)
  rescue ArgumentError
    false
  end

  def self.warm_cache
    release = fetch_from_github
    Rails.cache.write(CACHE_KEY, release, expires_in: CACHE_TTL)
  end

  def self.include_prerelease?
    Setting[:update_prerelease] == true
  end

  def self.fetch_from_github
    if include_prerelease?
      fetch_latest_from_all_releases
    else
      fetch_latest_stable_release
    end
  end

  def self.fetch_latest_stable_release
    uri = URI("https://api.github.com/repos/#{GITHUB_REPO}/releases/latest")
    body = github_get(uri)
    return nil unless body

    { tag: body["tag_name"].delete_prefix("v"), url: body["html_url"] }
  end

  def self.fetch_latest_from_all_releases
    uri = URI("https://api.github.com/repos/#{GITHUB_REPO}/releases?per_page=1")
    body = github_get(uri)
    return nil unless body

    release = body.is_a?(Array) ? body.first : body
    return nil unless release

    { tag: release["tag_name"].delete_prefix("v"), url: release["html_url"], prerelease: release["prerelease"] }
  end

  private_class_method def self.github_get(uri)
    http = Net::HTTP.new(uri.host, uri.port)
    http.use_ssl = true
    http.open_timeout = HTTP_OPEN_TIMEOUT
    http.read_timeout = HTTP_READ_TIMEOUT

    request = Net::HTTP::Get.new(uri)
    request["Accept"] = "application/vnd.github+json"
    request["X-GitHub-Api-Version"] = "2022-11-28"
    request["User-Agent"] = "Concerto/#{APP_VERSION}"

    response = http.request(request)
    return nil unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)
  rescue StandardError => e
    Rails.logger.error "UpdateChecker failed: #{e.class} - #{e.message}"
    nil
  end
end
