# frozen_string_literal: true

require "bundler/setup"
require "rspec/matchers"
require "metanorma/gb"
require "metanorma"

RSpec.describe Metanorma::Gb::Document::Builder do
  def build_bibdata(attributes)
    node = Metanorma::Document::Builder::Attributes.new(attributes)
    converter = Metanorma::Document::Builder::FlavorConverter.for("gb", node)
    described_class::Bibdata.build(node, converter: converter)
  end

  def build_root(source)
    core = Metanorma::Document::Builder::Source.parse(source)
    node = Metanorma::Document::Builder::Attributes.from_document(
      core, backend: "gb",
    )
    converter = Metanorma::Document::Builder::FlavorConverter.for("gb", node)
    Metanorma::Document::Builder.build(
      core, root_class: Metanorma::Gb::Document::Root,
            converter: converter, node: node,
    )
  end

  it "is the builder selected for the GB document root" do
    expect(Metanorma::Document::Builder.builder_class(
             Metanorma::Gb::Document::Root,
           )).to eq(described_class)
  end

  describe "national standard metadata" do
    subject(:bibdata) do
      build_bibdata(
        "docnumber" => "15843.1",
        "edition" => "1",
        "copyright-year" => "2017",
        "language" => "zh",
        "script" => "Hans",
        "title-main-zh" => "信息技术 安全技术 实体鉴别 第1部分：总则",
        "title-main-en" => "Information technology — Security techniques — " \
                           "Entity authentication — Part 1: General",
        "technical-committee-type" => "technical",
        "technical-committee" => "全国信息安全标准化技术委员会（SAC/TC 260）",
        "technical-committee-en" =>
          "National Information Security Standardization Technical Committee (SAC/TC 260)",
        "library-ics" => "35.040",
        "library-ccs" => "L80",
        "scope" => "national",
        "topic" => "method",
        "prefix" => "GB/T",
        "mandate" => "recommended",
        "proposer" => "全国信息安全标准化技术委员会（SAC/TC 260）",
        "proposer-en" =>
          "National Information Security Standardization Technical Committee (SAC/TC 260)",
        "authority" => "全国信息安全标准化技术委员会（SAC/TC 260）",
        "authority-en" =>
          "National Information Security Standardization Technical Committee (SAC/TC 260)",
      )
    end

    it "builds the GB docidentifier and structured identifier" do
      expect(bibdata).to be_a(Relaton::Gb::ItemData)
      expect(bibdata.schema_version).to be_nil
      expect(bibdata.docidentifier.map { |id| [id.type, id.content] })
        .to eq([["gb", "GB/T 15843.1—2017"]])
      expect(bibdata.ext.structuredidentifier.project_number.content)
        .to eq("GB/T 15843.1")
    end

    it "carries the bilingual titles and GB type" do
      expect(bibdata.title.map { |title| [title.language, title.type] })
        .to contain_exactly(
          ["en", "main"], ["en", "title-main"],
          ["zh", "main"], ["zh", "title-main"],
        )
      expect(bibdata.ext.gbtype.scope).to eq("national")
      expect(bibdata.ext.gbtype.prefix).to eq("GB")
      expect(bibdata.ext.gbtype.mandate).to eq("recommended")
      expect(bibdata.ext.gbtype.topic).to eq("method")
      expect(bibdata.ext.stagename.content).to eq("国家标准")
      expect(bibdata.ext.ccs.map(&:code)).to eq(["L80"])
    end

    it "names the contributors in legacy order with the resolved issuer" do
      roles = bibdata.contributor.map { |c| c.role.first.type }
      expect(roles).to eq(%w[publisher technical-committee authority
                             proposer issuer])
      committee = bibdata.contributor[1].organization.name
      expect(committee.map(&:content))
        .to eq(["全国信息安全标准化技术委员会（SAC/TC 260）",
                "National Information Security Standardization Technical Committee (SAC/TC 260)"])
      expect(committee.map(&:language)).to eq(%w[zh en])
      issuer = bibdata.contributor.last.organization.name.first.content
      expect(issuer)
        .to eq("中华人民共和国国家质量监督检验检疫总局 中国国家标准化管理委员会")
      expect(bibdata.copyright.first.owner.first.organization.name.first.content)
        .to eq(issuer)
    end

    it "records the GB committee in the extension" do
      committees = bibdata.ext.gbcommittee
      expect(committees.map(&:type)).to eq(%w[technical technical])
      expect(committees.map(&:language)).to eq([nil, "en"])
      expect(committees.last.content).to include("SAC/TC 260")
    end
  end

  describe "sector standard metadata" do
    subject(:bibdata) do
      build_bibdata(
        "docnumber" => "0003.2",
        "copyright-year" => "2012",
        "language" => "zh",
        "script" => "Hans",
        "title-main-zh" => "SM2椭圆曲线公钥密码算法 第2部分：数字签名算法",
        "title-main-en" => "SM2 Public Key Cryptographic Algorithms Based on " \
                           "Elliptic Curves — Part 2: Digital Signature Algorithm",
        "scope" => "sector",
        "topic" => "method",
        "prefix" => "GM/T",
        "mandate" => "recommended",
        "proposer" => "国家密码管理局",
        "authority" => "国家密码管理局",
      )
    end

    it "uses the sector prefix and issuing agency" do
      expect(bibdata.docidentifier.first.content).to eq("GM/T 0003.2—2012")
      expect(bibdata.ext.gbtype.scope).to eq("sector")
      expect(bibdata.ext.gbtype.prefix).to eq("GM")
      issuer = bibdata.contributor.last.organization.name.first.content
      expect(issuer).to eq("国家密码管理局")
    end
  end

  describe "body classification and drafting foreword" do
    let(:root) do
      build_root(<<~ADOC)
        = GB/T 1234—2024 信息技术 安全技术 测试

        :docnumber: 1234
        :copyright-year: 2024
        :language: zh
        :script: Hans
        :title-main-zh: 信息技术 安全技术 测试
        :title-main-en: Information technology — Test
        :scope: national
        :topic: method
        :prefix: GB/T
        :mandate: recommended
        :proposer: 国家密码管理局
        :authority: 国家密码管理局

        [NOTE]
        ====
        本文档为测试稿。
        ====

        == 目次

        前言 …… I

        == 前言

        前言正文。

        == 范围

        范围正文。
      ADOC
    end

    it "keeps the GB section order instead of hoisting preface sections" do
      titles = root.sections.clause.map { |clause| clause.title.text.join }
      expect(titles).to eq(["目次", "前言", "范围"])
      expect(root.sections.clause.last.type).to eq("scope")
    end

    it "adds the drafting credits to the foreword" do
      foreword = root.preface.foreword.first
      expect(foreword).not_to be_nil
      texts = foreword.paragraphs.map { |p| p.text.join }
      expect(texts).to include("本文件由国家密码管理局提出。")
      expect(texts).to include("本文件由国家密码管理局归口。")
    end
  end
end
