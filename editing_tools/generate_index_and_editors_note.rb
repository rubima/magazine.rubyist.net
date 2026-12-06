require 'erb'
require 'pathname'
require 'yaml'
require 'date'

class Article
  attr_reader :id, :path

  def initialize(file_path, release_no)
    @file_path = file_path
    pn = Pathname.new(@file_path.gsub('_posts', ''))
    @path = (pn.dirname + pn.basename('.md')).to_s
    slug = File.basename(@file_path, '.md').sub(/\A\d{4}-\d{2}-\d{2}-/, '')
    @id = "/articles/#{release_no}/#{slug}"
    @meta_data = fetch_meta_data!
  end

  def title
    @meta_data['title']
  end

  def author
    Array(@meta_data['authors']).filter_map do |entry|
      entry['name'].to_s.tr('　', ' ').strip if entry.is_a?(Hash)
    end.reject(&:empty?).join(', ')
  end

  private

  def fetch_meta_data!
    YAML.safe_load(File.read(@file_path)[/\A---\s*\n(.*?)\n---\s*$/m, 1], permitted_classes: [Date]) || {}
  end
end

release_no = ARGV[0]
release_date = ARGV[1]
release_dir = "articles/#{release_no}/_posts"
files = Dir.glob("#{release_dir}/*.md").sort.reject { |f| File.basename(f) =~ /(-index|EditorsNote)\.md\z/ }
foreword_regexp = /ForeWord\z/
foreword, articles = files.map { |f| Article.new(f, release_no) }.partition { |a| foreword_regexp.match?(a.id) }

index_template_path = "#{__dir__}/template/index.md.erb"

variables = {
  release_no: release_no,
  release_month: release_date.split('-')[0..1].join('-'),
  foreword: foreword[0],
  articles: articles
}
index_content = ERB.new(File.read(index_template_path), trim_mode: '-').result_with_hash(variables)
File.write("#{release_dir}/#{release_date}-index.md", index_content)

editors_note_template_path = "#{__dir__}/template/EditorsNote.md.erb"
editors_note_content = ERB.new(File.read(editors_note_template_path), trim_mode: '-').result_with_hash(release_no: release_no)
File.write("#{release_dir}/#{release_date}-#{release_no}-EditorsNote.md", editors_note_content)
