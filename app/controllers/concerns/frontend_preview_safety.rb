module FrontendPreviewSafety
  extend ActiveSupport::Concern

  private

  def signed_in_viewer?
    return @signed_in_viewer if defined?(@signed_in_viewer)

    warden = request.env["warden"]
    @signed_in_viewer = warden&.authenticate(scope: :user).present?
  end

  def set_preview_cache_headers
    vary = response.headers["Vary"].to_s.split(",").map(&:strip).reject(&:blank?)
    vary << "Cookie" unless vary.any? { |header| header.casecmp?("Cookie") }
    response.headers["Vary"] = vary.join(", ")
    response.headers["Cache-Control"] = "private, no-store" if signed_in_viewer?
  end
end
