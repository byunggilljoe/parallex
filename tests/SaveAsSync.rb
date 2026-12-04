# Run with /usr/bin/ruby tests/SaveAsSync.rb
require 'minitest/autorun'
require 'tmpdir'
require_relative '../src/sync'

class SaveAsSyncTest < Minitest::Test
  def setup
    @root = File.realpath(Dir.mktmpdir)
    @mac = File.join(@root, 'mac')
    @stage = File.join(@root, 'stage')
    [@mac, @stage].each { |dir| Dir.mkdir(dir) }
    @source = File.join(@mac, '원본.hwpx')
    @copy = File.join(@stage, '원본.hwpx')
    [@source, @copy].each { |path| File.write(path, 'original') }
    @record = File.join(@root, 'acbd1234.json')
    SaveSync.write_record(@record, 'source' => @source, 'stage' => @copy, 'base' => Digest::SHA256.file(@copy).hexdigest)
  end

  def teardown
    FileUtils.remove_entry_secure(@root)
  end

  def publish(name, data)
    hash = Digest::SHA256.hexdigest(data)
    File.write(File.join(@stage, hash + '.bin'), data)
    marker = File.join(@stage, "save-as-#{Digest::SHA256.hexdigest(name)}.json")
    File.write(marker, JSON.generate('name' => name, 'hash' => hash))
    marker
  end

  def apply
    SaveSync.apply(@record)
  end

  def publish_original(data)
    digest = Digest::SHA256.hexdigest(data)
    File.binwrite(File.join(@stage, digest + '.bin'), data)
    File.write(File.join(@stage, 'latest.txt'), digest)
  end

  def record
    JSON.parse(File.read(@record))
  end

  def test_move_folder_and_rename_followed_across_worker_restarts_and_atomic_saves
    apply # migrate the legacy record while the source is still present
    renamed = File.join(@root, '이동한 폴더')
    File.rename(@mac, renamed)
    target = File.join(renamed, '새 이름.hwpx')
    File.rename(File.join(renamed, '원본.hwpx'), target)
    Dir.mkdir(@mac)
    File.write(@source, 'different document at old path')
    publish_original('Windows save')
    apply
    assert_equal 'Windows save', File.read(target)
    assert_equal 'different document at old path', File.read(@source)
    assert_equal target, record['source']
    assert_equal target, record.dig('status', 'path')
    assert_equal 'saved', record.dig('status', 'kind')
    later = File.join(renamed, '두 번째.hwpx')
    File.rename(target, later)
    publish_original('following next inode')
    apply
    assert_equal 'following next inode', File.read(later)
    assert_equal later, record['source']
    publish('새 사본.hwpx', 'save as')
    apply
    assert_equal 'save as', File.read(File.join(renamed, '새 사본.hwpx'))
  end

  def test_follow_moved_save_as_and_preserve_concurrent_mac_edit
    name = 'second.hwpx'
    publish(name, 'first')
    apply
    moved = File.join(@root, '다른 폴더.hwpx')
    File.rename(File.join(@mac, name), moved)
    publish(name, 'second save')
    apply
    assert_equal 'second save', File.read(moved)
    refute File.exist?(File.join(@mac, name))
    File.write(moved, 'Mac change')
    publish(name, 'Windows change')
    apply
    saved = record.fetch('saveAs').values.first
    assert_equal 'Mac change', File.read(moved)
    assert_equal 'Windows change', File.read(saved.dig('status','path'))
    assert_equal 'conflict', saved.dig('status','kind')
    assert_equal @root, File.dirname(saved['source'])
  end

  def test_incomplete_and_failed_transfer_is_visible_until_retry_succeeds
    bytes = 'new content'
    hash = Digest::SHA256.hexdigest(bytes)
    File.write(File.join(@stage,'latest.txt'),hash)
    apply
    assert_equal 'pending', record.dig('status','kind')
    File.write(File.join(@stage, hash + '.bin'), 'corrupt')
    apply
    assert_equal 'error', record.dig('status','kind')
    assert_equal @source, record.dig('status','path')
    publish_original(bytes)
    apply
    assert_equal 'saved', record.dig('status','kind')
    assert_equal bytes, File.read(@source)
  end

  def test_restore_guard_preserves_original_and_saved_as_targets_across_retries
    Dir.mkdir(File.join(@root, 'Parallex Documents'))
    dest = File.join(@root, 'Parallex Documents', 'open-fixture')
    File.rename(@stage, dest)
    @stage = dest
    rec = record
    rec['stage'] = File.join(dest, '원본.hwpx')
    SaveSync.write_record(@record, rec)
    name = '저장 사본.hwpx'
    publish(name, 'current sibling')
    apply
    # Other registry entries can point to a separate share.
    other = File.join(@root, 'outside.json')
    SaveSync.write_record(other, rec.merge('stage' => File.join(@root, 'elsewhere', 'other.hwpx')))
    SaveSync.stub(:registry, @root) { 2.times { SaveSync.guard_restore(@root) } }
    refute JSON.parse(File.read(other)).key?('restoreGuard')
    publish_original('rollback original')
    publish(name, 'rollback sibling')
    2.times { apply }
    assert_equal 'original', File.read(@source)
    assert_equal 'current sibling', File.read(File.join(@mac,name))
    assert_equal 'rollback original', File.read(record.dig('status','path'))
    assert_equal 'rollback sibling', File.read(record.fetch('saveAs').values.first.dig('status','path'))
    assert_equal 4, Dir.children(@mac).size
  end

  def test_sibling_creation_updates_and_independent_original_saves
    name = '한글 수정본.hwpx'
    output = File.join(@mac, name)
    publish(name, 'draft')
    apply
    assert_equal 'draft', File.read(output)
    publish(name, 'second')
    hash = Digest::SHA256.hexdigest('edited original')
    File.write(File.join(@stage, hash + '.bin'), 'edited original')
    File.write(File.join(@stage, 'latest.txt'), hash)
    2.times.map { Thread.new { apply } }.each(&:value)
    assert_equal 'second', File.read(output)
    assert_equal 'edited original', File.read(@source)
    assert_equal 2, Dir.children(@mac).size
  end

  def test_name_collisions_mac_edits_and_retries
    name = 'report.docx'
    existing = File.join(@mac, name)
    File.write(existing, 'already on Mac')
    publish(name, 'new on Windows')
    2.times { apply }
    win = File.join(@mac, 'report (Windows acbd1234).docx')
    assert_equal 'already on Mac', File.read(existing)
    assert_equal 'new on Windows', File.read(win)
    File.write(win, 'concurrent Mac revision')
    publish(name, 'Windows revision')
    apply
    assert_equal 'concurrent Mac revision', File.read(win)
    next_version = File.join(@mac, 'report (Windows acbd1234 2).docx')
    assert_equal 'Windows revision', File.read(next_version)
    publish(name, 'follow-up')
    2.times { apply }
    assert_equal 'follow-up', File.read(next_version)
    assert_equal 4, Dir.children(@mac).size
  end

  def test_save_as_excel_and_powerpoint_outputs
    %w[budget.xlsx deck.pptx].each { |name| publish(name, 'office edit') }
    apply
    %w[budget.xlsx deck.pptx].each do |name|
      assert_equal 'office edit', File.read(File.join(@mac,name))
    end
  end

  def test_rejects_partial_markers_bad_payloads_symlinks_and_other_paths
    ['../escape.doc', '..\\escape.doc', '~$word.docx', '.hidden.hwp', 'no.exe'].each { |name| publish(name, 'reject') }
    name = 'good.HWP'
    marker = publish(name, 'good')
    File.write(marker, '{')
    apply
    assert_equal ['원본.hwpx'], Dir.children(@mac)
    publish(name, 'good')
    bytes = File.join(@stage, Digest::SHA256.hexdigest('good') + '.bin')
    File.write(bytes, 'partial')
    apply
    assert_equal ['원본.hwpx'], Dir.children(@mac)
    File.unlink(bytes)
    File.symlink(@source, bytes)
    apply
    assert_equal ['원본.hwpx'], Dir.children(@mac)
    File.unlink(bytes)
    publish(name, 'good')
    File.symlink(@source, File.join(@mac, name))
    apply
    assert_equal 'original', File.read(@source)
    assert_equal 'good', File.read(File.join(@mac, 'good (Windows acbd1234).HWP'))
    refute File.exist?(File.join(@root, 'escape.doc'))
  end

  def test_recovery_after_file_install_before_registry_commit_and_newer_guest_save
    name = 'recover.hwp'
    target = File.join(@mac, name)
    File.write(target, 'first')
    record = JSON.parse(File.read(@record))
    stat = File.stat(target)
    key = Digest::SHA256.hexdigest(name)
    record['saveAs'] = { key => { 'name' => name, 'source' => target,
                                 'pendingFile' => [stat.dev, stat.ino, Digest::SHA256.file(target).hexdigest] } }
    SaveSync.write_record(@record, record)
    publish(name, 'second')
    apply
    assert_equal 'second', File.read(target)
    assert_equal 2, Dir.children(@mac).size
    assert_nil JSON.parse(File.read(@record)).fetch('saveAs').fetch(key)['pendingFile']
  end
end
