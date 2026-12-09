require "test_helper"

class RssFeedsControllerTest < ActionDispatch::IntegrationTest
  setup do
    stub_rss_feeds
    @rss_feed = rss_feeds(:yahoo_rssfeed)
    @system_admin = users(:system_admin)
  end

  test "should get new with group admin" do
    sign_in users(:admin)  # group admin
    get new_rss_feed_url
    assert_response :success
  end

  test "should create rss_feed with group admin" do
    sign_in users(:admin)  # group admin
    assert_difference("RssFeed.count") do
      post rss_feeds_url, params: { rss_feed: { description: @rss_feed.description, name: @rss_feed.name, url: @rss_feed.url,
        formatter: @rss_feed.formatter, group_id: groups(:feed_one_owners).id } }
    end

    assert_redirected_to rss_feed_url(RssFeed.last)
  end

  test "should show rss_feed" do
    get rss_feed_url(@rss_feed)
    assert_response :success
  end

  test "should get edit with system admin" do
    sign_in @system_admin
    get edit_rss_feed_url(@rss_feed)
    assert_response :success
  end

  test "should update rss_feed with system admin" do
    sign_in @system_admin
    patch rss_feed_url(@rss_feed), params: { rss_feed: { description: @rss_feed.description, name: @rss_feed.name, url: @rss_feed.url,
      formatter: @rss_feed.formatter } }
    assert_redirected_to rss_feed_url(@rss_feed)
  end

  test "update changes url and formatter, which live in config" do
    sign_in @system_admin
    patch rss_feed_url(@rss_feed), params: { rss_feed: { url: "https://example.com/new.xml", formatter: "ticker" } }
    assert_redirected_to rss_feed_url(@rss_feed)

    @rss_feed.reload
    assert_equal "https://example.com/new.xml", @rss_feed.url
    assert_equal "ticker", @rss_feed.formatter
  end

  test "should destroy rss_feed with system admin" do
    sign_in @system_admin
    assert_difference("RssFeed.count", -1) do
      delete rss_feed_url(@rss_feed)
    end

    assert_response :see_other
    assert_redirected_to feeds_url
  end

  test "should cleanup unused content with system admin" do
    sign_in @system_admin
    delete cleanup_rss_feed_url(@rss_feed)
    assert_response :see_other
    assert_redirected_to rss_feed_url(@rss_feed)
  end

  # Authorization tests
  test "should allow group admin to create rss_feed" do
    sign_in users(:admin)  # admin is a group admin
    assert_difference("RssFeed.count") do
      post rss_feeds_url, params: { rss_feed: { description: "RSS Test Feed", name: "Test RSS Feed", url: "https://example.com/rss", formatter: "headlines",
        group_id: groups(:moderators).id } }
    end
    assert_redirected_to rss_feed_url(RssFeed.last)
  end

  test "should not allow non-group-admin to create rss_feed" do
    sign_in users(:non_member)  # not a group admin
    assert_no_difference("RssFeed.count") do
      post rss_feeds_url, params: { rss_feed: { description: "RSS Test Feed", name: "Test RSS Feed", url: "https://example.com/rss", formatter: "headlines" } }
    end
    assert_redirected_to root_url
    assert_equal "You are not authorized to perform this action.", flash[:alert]
  end

  test "should allow system admin to update rss_feed" do
    sign_in @system_admin
    patch rss_feed_url(@rss_feed), params: { rss_feed: { name: "Updated by system admin" } }
    assert_redirected_to rss_feed_url(@rss_feed)
    @rss_feed.reload
    assert_equal "Updated by system admin", @rss_feed.name
  end

  test "should allow group admin to update rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:admin)  # admin is admin of feed_one_owners
    patch rss_feed_url(test_feed), params: { rss_feed: { name: "Updated by group admin" } }
    assert_redirected_to rss_feed_url(test_feed)
    test_feed.reload
    assert_equal "Updated by group admin", test_feed.name
  end

  test "should allow group member to update rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:regular)  # regular is member of feed_one_owners
    patch rss_feed_url(test_feed), params: { rss_feed: { name: "Updated by group member" } }
    assert_redirected_to rss_feed_url(test_feed)
    test_feed.reload
    assert_equal "Updated by group member", test_feed.name
  end

  test "should not allow non-group member to update rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:non_member)  # non_member is not in feed_one_owners
    patch rss_feed_url(test_feed), params: { rss_feed: { name: "Unauthorized update" } }
    assert_redirected_to root_url
    assert_equal "You are not authorized to perform this action.", flash[:alert]
    test_feed.reload
    assert_not_equal "Unauthorized update", test_feed.name
  end

  test "should allow system admin to destroy rss_feed" do
    sign_in @system_admin
    assert_difference("RssFeed.count", -1) do
      delete rss_feed_url(@rss_feed)
    end
    assert_redirected_to feeds_url
  end

  test "should allow group admin to destroy rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:admin)  # admin is admin of feed_one_owners
    assert_difference("RssFeed.count", -1) do
      delete rss_feed_url(test_feed)
    end
    assert_redirected_to feeds_url
  end

  test "should not allow group member to destroy rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:regular)  # regular is only a member, not admin
    assert_no_difference("RssFeed.count") do
      delete rss_feed_url(test_feed)
    end
    assert_redirected_to root_url
    assert_equal "You are not authorized to perform this action.", flash[:alert]
  end

  test "should not allow non-group member to destroy rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:non_member)  # non_member is not in feed_one_owners
    assert_no_difference("RssFeed.count") do
      delete rss_feed_url(test_feed)
    end
    assert_redirected_to root_url
    assert_equal "You are not authorized to perform this action.", flash[:alert]
  end

  test "should allow system admin to refresh rss_feed" do
    sign_in @system_admin
    # Just test that authorized user can access the action
    # The actual refresh behavior is tested in model tests
    assert_nothing_raised do
      get refresh_rss_feed_url(@rss_feed)
    end
    assert_redirected_to rss_feed_url(@rss_feed)
  end

  test "should allow group member to refresh rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:regular)  # regular is member of feed_one_owners
    # Just test that authorized user can access the action
    # The actual refresh behavior is tested in model tests
    assert_nothing_raised do
      get refresh_rss_feed_url(test_feed)
    end
    assert_redirected_to rss_feed_url(test_feed)
  end

  test "should not allow non-group member to refresh rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:non_member)  # non_member is not in feed_one_owners
    get refresh_rss_feed_url(test_feed)
    assert_redirected_to root_url
    assert_equal "You are not authorized to perform this action.", flash[:alert]
  end

  test "should allow system admin to cleanup rss_feed" do
    sign_in @system_admin
    # Just test that authorized user can access the action
    # The actual cleanup behavior is tested in model tests
    delete cleanup_rss_feed_url(@rss_feed)
    assert_redirected_to rss_feed_url(@rss_feed)
  end

  test "should allow group member to cleanup rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:regular)  # regular is member of feed_one_owners
    delete cleanup_rss_feed_url(test_feed)
    assert_redirected_to rss_feed_url(test_feed)
  end

  test "should not allow non-group member to cleanup rss_feed" do
    test_feed = rss_feeds(:test_rssfeed)  # belongs to feed_one_owners
    sign_in users(:non_member)  # non_member is not in feed_one_owners
    delete cleanup_rss_feed_url(test_feed)
    assert_redirected_to root_url
    assert_equal "You are not authorized to perform this action.", flash[:alert]
  end

  test "anonymous users are sent to sign in from new and edit" do
    get new_rss_feed_url
    assert_redirected_to new_user_session_url

    get edit_rss_feed_url(@rss_feed)
    assert_redirected_to new_user_session_url
  end

  test "refresh shows an alert instead of erroring when the feed is unreachable" do
    stub_request(:get, @rss_feed.url).to_return(status: 404)
    sign_in @system_admin

    get refresh_rss_feed_url(@rss_feed)

    assert_redirected_to rss_feed_url(@rss_feed)
    assert_match "could not be refreshed", flash[:alert]
  end

  test "show displays approved content and hides pending and rejected submissions" do
    approved = RichText.create!(
      name: "Approved RSS Item",
      text: "Approved body",
      render_as: "plaintext",
      duration: 10,
      user: users(:system_user)
    )
    pending = RichText.create!(
      name: "Pending User Item",
      text: "Pending body",
      render_as: "plaintext",
      duration: 10,
      user: users(:non_member)
    )
    rejected = RichText.create!(
      name: "Rejected User Item",
      text: "Rejected body",
      render_as: "plaintext",
      duration: 10,
      user: users(:non_member)
    )

    assert Submission.create!(content: approved, feed: @rss_feed).approved?
    assert Submission.create!(content: pending, feed: @rss_feed).pending?
    rejected_submission = Submission.create!(content: rejected, feed: @rss_feed)
    rejected_submission.moderate!(status: :rejected, moderator: @system_admin, reason: "Not appropriate")

    get rss_feed_url(@rss_feed)
    assert_response :success
    assert_select "a[href='#{rich_text_path(approved)}']"
    assert_select "a[href='#{rich_text_path(pending)}']", count: 0
    assert_select "a[href='#{rich_text_path(rejected)}']", count: 0
    assert_select "span", text: "1 current item"

    sign_in users(:non_member)
    get rss_feed_url(@rss_feed)
    assert_response :success
    assert_select "a[href='#{rich_text_path(approved)}']"
    assert_select "a[href='#{rich_text_path(pending)}']", count: 0
    assert_select "a[href='#{rich_text_path(rejected)}']", count: 0
    assert_select "span", text: "1 current item"
  end

  test "show unused count only reflects managed system-generated unused content" do
    manual_unused = RichText.create!(
      name: "Manual (unused)",
      text: "",
      render_as: "plaintext",
      end_time: 1.hour.ago,
      user: users(:regular)
    )
    Submission.create!(content: manual_unused, feed: @rss_feed)

    get rss_feed_url(@rss_feed)
    assert_response :success
    assert_select "span", text: /unused item/, count: 0

    system_unused = RichText.create!(
      name: "Yahoo News RSS (unused)",
      text: "",
      render_as: "plaintext",
      end_time: 1.hour.ago,
      user: users(:system_user)
    )
    Submission.create!(content: system_unused, feed: @rss_feed)

    get rss_feed_url(@rss_feed)
    assert_response :success
    assert_select "span", text: "1 unused item"
  end
end
