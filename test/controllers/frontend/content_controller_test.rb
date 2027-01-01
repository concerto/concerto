require "test_helper"

class Frontend::ContentControllerTest < ActionDispatch::IntegrationTest
  test "should get main content" do
    get frontend_content_url(screen_id: screens(:one).id, field_id: fields(:main).id, position_id: positions(:two_graphic).id)
    assert_response :success
    # The graphic plus two short rich texts; Main is their only subscribed
    # field, so they render there however oversized the font gets.
    assert_equal 3, response.parsed_body.length
  end

  test "should get ticker content" do
    get frontend_content_url(screen_id: screens(:two).id, field_id: fields(:ticker).id, position_id: positions(:two_ticker).id)
    assert_response :success
    # Two rich texts. A graphic is subscribed here too, but its aspect ratio
    # is so far from the ticker's that it would be unrecognisable, and the
    # ticker is its only subscribed field — so it is held back rather than
    # rendered unreadably.
    assert_equal 2, response.parsed_body.length
  end

  test "should prefer active pinned content over subscriptions" do
    setup_pinned_content_scenario

    # Create active pinned content
    active_pinned_content = RichText.create!(
      name: "Pinned Content",
      text: "Pinned Content " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    # Create FieldConfig
    FieldConfig.create!(screen: @screen, field: @field, pinned_content: active_pinned_content)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    data = response.parsed_body
    # Should only contain pinned content
    assert_equal 1, data.length
    assert_equal active_pinned_content.id, data.first["id"]
  end

  test "should fallback to subscriptions if pinned content is expired" do
    setup_pinned_content_scenario

    # Create expired pinned content
    expired_pinned_content = RichText.create!(
      name: "Expired Pinned Content",
      text: "Expired Pinned Content " * 20,
      user: users(:admin),
      duration: 10,
      end_time: 1.day.ago,
      config: { render_as: "plaintext" }
    )

    FieldConfig.create!(screen: @screen, field: @field, pinned_content: expired_pinned_content)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    data = response.parsed_body
    # Should contain subscription content
    assert data.any? { |c| c["id"] == @active_subscription_content.id }
    # Should NOT contain pinned content (it's expired)
    assert_not data.any? { |c| c["id"] == expired_pinned_content.id }
  end

  test "should only return active content from subscriptions" do
    setup_subscription_scenario

    # Create active content (should be returned)
    active_content = RichText.create!(
      name: "Active Content",
      text: "Active Content " * 20,
      user: users(:admin),
      duration: 10,
      start_time: 1.hour.ago,
      end_time: 1.hour.from_now,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: active_content, feed: @feed)

    # Create expired content (should NOT be returned)
    expired_content = RichText.create!(
      name: "Expired Content",
      text: "Expired Content " * 20,
      user: users(:admin),
      duration: 10,
      start_time: 2.days.ago,
      end_time: 1.day.ago,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: expired_content, feed: @feed)

    # Create upcoming content (should NOT be returned)
    upcoming_content = RichText.create!(
      name: "Upcoming Content",
      text: "Upcoming Content " * 20,
      user: users(:admin),
      duration: 10,
      start_time: 1.hour.from_now,
      end_time: 2.hours.from_now,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: upcoming_content, feed: @feed)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    data = response.parsed_body
    # Should only contain active content
    assert_equal 1, data.length
    assert_equal active_content.id, data.first["id"]
    # Should NOT contain expired content
    assert_not data.any? { |c| c["id"] == expired_content.id }
    # Should NOT contain upcoming content
    assert_not data.any? { |c| c["id"] == upcoming_content.id }
  end

  test "should filter out expired subscription content" do
    setup_subscription_scenario

    # Create only expired content
    expired_content = RichText.create!(
      name: "Expired Content",
      text: "Expired Content " * 20,
      user: users(:admin),
      duration: 10,
      end_time: 1.day.ago,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: expired_content, feed: @feed)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    data = response.parsed_body
    # Should be empty (no active content)
    assert_equal 0, data.length
  end

  test "should filter out upcoming subscription content" do
    setup_subscription_scenario

    # Create only upcoming content
    upcoming_content = RichText.create!(
      name: "Upcoming Content",
      text: "Upcoming Content " * 20,
      user: users(:admin),
      duration: 10,
      start_time: 1.hour.from_now,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: upcoming_content, feed: @feed)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    data = response.parsed_body
    # Should be empty (no active content)
    assert_equal 0, data.length
  end

  test "should return content without start/end times from subscriptions" do
    setup_subscription_scenario

    # Create content without start/end times (always active)
    always_active_content = RichText.create!(
      name: "Always Active Content",
      text: "Always Active Content " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: always_active_content, feed: @feed)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    data = response.parsed_body
    # Should contain the always-active content
    assert_equal 1, data.length
    assert_equal always_active_content.id, data.first["id"]
  end

  test "should use random ordering by default" do
    setup_subscription_scenario

    content1 = RichText.create!(
      name: "Content 1",
      text: "Content 1 " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: content1, feed: @feed)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    # Verify content is returned (ordering is non-deterministic)
    assert response.parsed_body.any?
  end

  test "should use weighted ordering when configured" do
    setup_subscription_scenario

    # Create FieldConfig with weighted strategy
    FieldConfig.create!(
      screen: @screen,
      field: @field,
      ordering_strategy: "weighted"
    )

    content1 = RichText.create!(
      name: "Content 1",
      text: "Content 1 " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: content1, feed: @feed)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    # Note: This test verifies that the weighted strategy is applied without errors.
    # It does not verify the actual weighting behavior - that's covered by unit tests.
    assert response.parsed_body.any?
  end

  test "should use strict priority ordering when configured" do
    setup_subscription_scenario

    # Create FieldConfig with strict_priority strategy
    FieldConfig.create!(
      screen: @screen,
      field: @field,
      ordering_strategy: "strict_priority"
    )

    content1 = RichText.create!(
      name: "Content 1",
      text: "Content 1 " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: content1, feed: @feed)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    # Verify content is returned
    assert response.parsed_body.any?
  end

  test "should apply ordering strategy to multiple feeds" do
    setup_subscription_scenario

    # Create another feed with higher weight
    feed2 = Feed.create!(name: "High Priority Feed", group: groups(:feed_one_owners))
    subscription2 = Subscription.create!(screen: @screen, field: @field, feed: feed2, weight: 10)

    # Set original subscription to lower weight
    Subscription.find_by(screen: @screen, field: @field, feed: @feed).update!(weight: 2)

    # Create FieldConfig with strict_priority strategy
    FieldConfig.create!(
      screen: @screen,
      field: @field,
      ordering_strategy: "strict_priority"
    )

    # Add content to lower priority feed
    low_content = RichText.create!(
      name: "Low Priority Content",
      text: "Low Priority Content " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: low_content, feed: @feed)

    # Add content to high priority feed
    high_content = RichText.create!(
      name: "High Priority Content",
      text: "High Priority Content " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: high_content, feed: feed2)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success

    data = response.parsed_body
    # Should only contain high priority content
    assert_equal 1, data.length
    assert_equal high_content.id, data.first["id"]
  end

  test "renders content only in its best-fit field when a feed spans multiple fields" do
    setup_multi_field_scenario

    # A wall of text renders at a readable size only in the large Main.
    main_content = create_richtext("a" * 400)
    # Six authored lines drop into the tall narrow Sidebar without a single
    # forced break; Main would render them larger but further off target.
    items = %w[Soup Salad Chili Wrap Ziti Bowl].map { |item| "<li>#{item}</li>" }.join
    sidebar_content = create_richtext("<ul>#{items}</ul>", render_as: "html")

    main_ids = ids_for(field: fields(:main), position: positions(:two_graphic))
    sidebar_ids = ids_for(field: fields(:sidebar), position: positions(:two_sidebar))

    assert_includes main_ids, main_content.id
    assert_not_includes main_ids, sidebar_content.id

    assert_includes sidebar_ids, sidebar_content.id
    assert_not_includes sidebar_ids, main_content.id

    # Every piece of content renders in exactly one of the two fields.
    assert_equal [ main_content.id, sidebar_content.id ].sort, (main_ids + sidebar_ids).sort
  end

  test "renders poor-fit content in its least-bad field instead of dropping it" do
    # Subscribe the feed only to the two small fields (Sidebar and Ticker).
    # A wall of text fits neither well, but content must never silently
    # disappear (issue #1829) — it renders in the least-bad of the two.
    setup_multi_field_scenario(fields: [ fields(:sidebar), fields(:ticker) ])

    huge = create_richtext("c" * 1000)   # illegible in the Ticker, readable in the Sidebar
    small = create_richtext("d" * 40)    # a comfortable one-line Ticker

    assert_equal 0.0, huge.fit_score(positions(:two_ticker)), "the ticker is disqualified for it"
    assert huge.fit_score(positions(:two_sidebar)).positive?, "the sidebar can still carry it"

    sidebar_ids = ids_for(field: fields(:sidebar), position: positions(:two_sidebar))
    ticker_ids = ids_for(field: fields(:ticker), position: positions(:two_ticker))

    assert_includes sidebar_ids, huge.id
    assert_not_includes ticker_ids, huge.id

    assert_includes ticker_ids, small.id
    assert_not_includes sidebar_ids, small.id
  end

  test "renders awkward but legible content subscribed to a single field" do
    # The second #1829 regression: a 134-char string subscribed only to the
    # Ticker must render there — its only home — not vanish. It wraps to two
    # lines at ~0.9", which is small but perfectly readable.
    setup_multi_field_scenario(fields: [ fields(:ticker) ])

    content = create_richtext("e" * 134)

    assert_includes ids_for(field: fields(:ticker), position: positions(:two_ticker)), content.id
  end

  test "renders html-only content even though its text length is unmeasurable" do
    setup_multi_field_scenario

    embed = create_richtext("<a href='https://example.com'></a>", render_as: "html")

    main_ids = ids_for(field: fields(:main), position: positions(:two_graphic))
    sidebar_ids = ids_for(field: fields(:sidebar), position: positions(:two_sidebar))

    # It can't be measured, so it renders in exactly one field rather than
    # being dropped (or duplicated across both).
    assert_equal 1, (main_ids + sidebar_ids).count(embed.id)
  end

  test "holds back content that would be illegible everywhere it is subscribed" do
    # The one path that withholds content, and deliberately a narrow one: a
    # wall of text in a thin ticker renders at a size nobody can read, and
    # showing that is not better than showing nothing. Only illegibly small
    # ever qualifies — never merely awkward, and never oversized.
    setup_multi_field_scenario(fields: [ fields(:ticker) ])

    novel = create_richtext("f" * 4000)

    assert_not_includes ids_for(field: fields(:ticker), position: positions(:two_ticker)), novel.id
  end

  test "does not render content with nothing to show" do
    setup_multi_field_scenario(fields: [ fields(:main) ])

    blank = create_richtext("   ")

    assert_not_includes ids_for(field: fields(:main), position: positions(:two_graphic)), blank.id
  end

  test "should include config version header" do
    screen = screens(:one)
    get frontend_content_url(screen_id: screen.id, field_id: fields(:main).id, position_id: positions(:two_graphic).id)
    assert_response :success

    config_version = response.headers["X-Config-Version"]
    assert_not_nil config_version
    assert_equal 32, config_version.length
    assert_match(/^[a-f0-9]{32}$/, config_version)
  end

  test "should throttle last_seen_at updates without modifying updated_at" do
    screen = screens(:one)
    assert_nil screen.last_seen_at
    original_updated_at = screen.updated_at

    get frontend_content_url(screen_id: screen.id, field_id: fields(:main).id, position_id: positions(:two_graphic).id)
    assert_response :success
    screen.reload
    first_seen_at = screen.last_seen_at
    assert_not_nil first_seen_at
    assert_equal original_updated_at, screen.updated_at

    # Polling again within 1 minute should not rewrite last_seen_at.
    travel 30.seconds do
      get frontend_content_url(screen_id: screen.id, field_id: fields(:main).id, position_id: positions(:two_graphic).id)
      assert_response :success
      assert_equal first_seen_at, screen.reload.last_seen_at
    end

    # Polling after 1 minute should refresh last_seen_at without touching updated_at.
    travel 2.minutes do
      get frontend_content_url(screen_id: screen.id, field_id: fields(:main).id, position_id: positions(:two_graphic).id)
      assert_response :success
      screen.reload
      assert_operator screen.last_seen_at, :>, first_seen_at
      assert_equal original_updated_at, screen.updated_at
    end
  end

  test "unauthenticated request returns raw HTML for subscribed and pinned rich text with Vary Cookie" do
    setup_subscription_scenario
    raw_html = '<p><strong>Hello</strong></p><img src="x" onerror="alert(1)"><script>alert(2)</script>'
    subscribed = create_richtext(raw_html, render_as: "html")

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success
    assert_includes response.headers["Vary"].to_s.split(",").map(&:strip), "Cookie"
    item = response.parsed_body.find { |c| c["id"] == subscribed.id }
    assert_equal raw_html, item["text"]

    pinned = RichText.create!(
      name: "Pinned HTML",
      text: raw_html,
      user: users(:admin),
      duration: 10,
      config: { render_as: "html" }
    )
    FieldConfig.create!(screen: @screen, field: @field, pinned_content: pinned)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success
    assert_includes response.headers["Vary"].to_s.split(",").map(&:strip), "Cookie"
    assert_equal raw_html, response.parsed_body.first["text"]
  end

  test "signed-in requests sanitize HTML rich text and leave plaintext untouched" do
    setup_subscription_scenario
    raw_html = '<p><strong>Safe</strong> <a href="javascript:alert(1)">Link</a></p>' \
               '<script>alert(1)</script><img src="x" onerror="alert(1)"><svg onload="alert(1)"></svg>'
    raw_plain = "2 < 3 && <script>x</script>"
    html_content = create_richtext(raw_html, render_as: "html")
    plain_content = create_richtext(raw_plain, render_as: "plaintext")

    [ users(:admin), users(:regular) ].each do |viewer|
      sign_in viewer

      get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
      assert_response :success
      assert_includes response.headers["Vary"].to_s.split(",").map(&:strip), "Cookie"
      cache_control = response.headers["Cache-Control"].to_s
      assert_includes cache_control, "private"
      assert_includes cache_control, "no-store"

      html_item = response.parsed_body.find { |c| c["id"] == html_content.id }
      plain_item = response.parsed_body.find { |c| c["id"] == plain_content.id }

      assert_includes html_item["text"], "<strong>Safe</strong>"
      assert_not_includes html_item["text"], "<script"
      assert_not_includes html_item["text"], "onerror"
      assert_not_includes html_item["text"], "<svg"
      assert_not_includes html_item["text"], "javascript:"
      assert_equal raw_plain, plain_item["text"]

      sign_out viewer
    end

    # Also verify pinned HTML content is sanitized when signed in.
    FieldConfig.create!(screen: @screen, field: @field, pinned_content: html_content)
    sign_in users(:admin)

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success
    pinned_item = response.parsed_body.first
    assert_equal html_content.id, pinned_item["id"]
    assert_includes pinned_item["text"], "<strong>Safe</strong>"
    assert_not_includes pinned_item["text"], "<script"
    assert_not_includes pinned_item["text"], "onerror"
    assert_includes response.headers["Cache-Control"].to_s, "no-store"
  end

  test "remember-me cookie request sanitizes HTML rich text and sets no-store" do
    setup_subscription_scenario
    raw_html = '<p><strong>Remembered</strong></p><img src="x" onerror="alert(1)">'
    html_content = create_richtext(raw_html, render_as: "html")

    post user_session_url, params: {
      user: {
        email: users(:regular).email,
        password: "password123",
        remember_me: "1"
      }
    }
    assert cookies["remember_user_token"].present?, "expected remember_user_token cookie to be set"

    # Drop the session cookie so authentication relies solely on remember_user_token.
    session_key = Rails.application.config.session_options[:key]
    cookies.delete(session_key) if session_key
    response.cookies.keys.reject { |k| k == "remember_user_token" }.each { |k| cookies.delete(k) }

    get frontend_content_url(screen_id: @screen.id, field_id: @field.id, position_id: @position.id)
    assert_response :success
    assert_includes response.headers["Vary"].to_s.split(",").map(&:strip), "Cookie"
    assert_includes response.headers["Cache-Control"].to_s, "private"
    assert_includes response.headers["Cache-Control"].to_s, "no-store"

    item = response.parsed_body.find { |c| c["id"] == html_content.id }
    assert_includes item["text"], "<strong>Remembered</strong>"
    assert_not_includes item["text"], "onerror"
  end

  private

  # Screen 1 (Template Two) with one feed subscribed to several fields, so the
  # same content is a candidate for multiple positions and must be deduped.
  def setup_multi_field_scenario(fields: [ fields(:main), fields(:sidebar) ])
    @screen = screens(:one)
    Subscription.where(screen: @screen).destroy_all
    FieldConfig.where(screen: @screen).destroy_all

    @feed = Feed.create!(name: "Multi-field Feed", group: groups(:feed_one_owners))
    fields.each { |field| Subscription.create!(screen: @screen, field: field, feed: @feed) }
  end

  def create_richtext(text, render_as: "plaintext")
    content = RichText.create!(
      name: "Content #{text.first}#{text.length}",
      text: text,
      user: users(:admin),
      duration: 10,
      config: { render_as: render_as }
    )
    Submission.create!(content: content, feed: @feed)
    content
  end

  def ids_for(field:, position:)
    get frontend_content_url(screen_id: @screen.id, field_id: field.id, position_id: position.id)
    assert_response :success
    response.parsed_body.map { |c| c["id"] }
  end

  def setup_subscription_scenario
    @screen = screens(:one)
    @field = fields(:main)
    @position = positions(:one)

    # Cleanup existing data to avoid fixture interference
    Subscription.where(screen: @screen, field: @field).destroy_all
    FieldConfig.where(screen: @screen, field: @field).destroy_all

    # Setup feed and subscription
    @feed = Feed.create!(name: "Test Feed", group: groups(:feed_one_owners))
    Subscription.create!(screen: @screen, field: @field, feed: @feed)
  end

  def setup_pinned_content_scenario
    @screen = screens(:one)
    @field = fields(:main)
    @position = positions(:one)

    # Cleanup existing data to avoid fixture interference
    Subscription.where(screen: @screen, field: @field).destroy_all
    FieldConfig.where(screen: @screen, field: @field).destroy_all

    # Setup common subscription content
    @feed = Feed.create!(name: "Test Feed", group: groups(:feed_one_owners))
    @active_subscription_content = RichText.create!(
      name: "Subscription Content",
      text: "Subscription Content " * 20,
      user: users(:admin),
      duration: 10,
      config: { render_as: "plaintext" }
    )
    Submission.create!(content: @active_subscription_content, feed: @feed)
    Subscription.create!(screen: @screen, field: @field, feed: @feed)
  end
end
