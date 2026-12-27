import 'package:flutter/material.dart';

import '../utils/constants.dart';
import '../widgets/app_drawer.dart';
import '../services/local_db.dart';
import '../services/storage_service.dart';
import '../services/wardrobe_ai_service.dart';
import 'weather_scaffold.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatMessage {
  final String text;
  final bool isUser;
  final bool isError;

  const _ChatMessage({
    required this.text,
    required this.isUser,
    this.isError = false,
  });
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final List<_ChatMessage> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _occasionController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late TabController _tabController;
  bool _isLoading = false;
  bool _isRecommending = false;
  bool _hasRequestedRecommendation = false;
  String? _recommendationMessage;
  String? _recommendationError;
  List<Map<String, dynamic>> _recommendedItems = [];

  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 600),
      vsync: this,
    );
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOut),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.2),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _animationController.forward();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _animationController.dispose();
    _controller.dispose();
    _occasionController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _sendMessage() async {
    final String text = _controller.text.trim();
    if (text.isEmpty || _isLoading) return;

    setState(() {
      _messages.add(_ChatMessage(text: text, isUser: true));
      _controller.clear();
      _isLoading = true;
    });
    _scrollToBottom();

    try {
      final items = await DBHelper.instance.getItems();
      final itemDetails = items
          .take(40)
          .map((item) {
            final name = item['brand']?.toString().trim();
            final category = item['mainCategory']?.toString().trim();
            final subcategory = item['category']?.toString().trim();
            final colors = item['colors']?.toString().trim();
            return [
              if (name != null && name.isNotEmpty) name,
              if (category != null && category.isNotEmpty) category,
              if (subcategory != null && subcategory.isNotEmpty) subcategory,
              if (colors != null && colors.isNotEmpty) 'colors: $colors',
            ].join(' - ');
          })
          .where((line) => line.isNotEmpty)
          .join('; ');
      final wardrobeSummary =
          items.isEmpty
              ? 'The user has no saved wardrobe items yet.'
              : 'The user has ${items.length} saved item(s). '
                  '${itemDetails.isEmpty ? 'No names or categories are available.' : 'Items: $itemDetails'}'
                  '${items.length > 40 ? '; only the first 40 are listed' : ''}.';
      final conversation =
          _messages
              .where((message) => !message.isError)
              .map(
                (message) => {
                  'role': message.isUser ? 'user' : 'assistant',
                  'content': message.text,
                },
              )
              .toList();
      final recentConversation =
          conversation.length > 12
              ? conversation.sublist(conversation.length - 12)
              : conversation;
      final reply = await WardrobeAiService.reply(
        conversation: recentConversation,
        wardrobeSummary: wardrobeSummary,
      );

      if (!mounted) return;
      setState(() {
        _messages.add(_ChatMessage(text: reply, isUser: false));
        _isLoading = false;
      });
    } catch (e) {
      _showError('Could not get an AI response: $e');
    }
    _scrollToBottom();
  }

  Future<void> _generateRecommendation() async {
    if (_isRecommending) return;
    setState(() {
      _isRecommending = true;
      _hasRequestedRecommendation = true;
      _recommendationError = null;
      _recommendationMessage = null;
      _recommendedItems = [];
    });

    try {
      final items = await DBHelper.instance.getItems();
      final photographedItems = items.where(StorageService.hasPhoto).toList();
      if (photographedItems.isEmpty) {
        throw StateError(
          'Add photos to your wardrobe before asking for an outfit recommendation.',
        );
      }

      final recommendation = await WardrobeAiService.recommendOutfit(
        items: photographedItems,
        occasion: _occasionController.text,
      );
      final itemsById = <int, Map<String, dynamic>>{};
      for (final item in photographedItems) {
        final id = int.tryParse(item['id']?.toString() ?? '');
        if (id != null) itemsById[id] = item;
      }
      final recommendedItems =
          recommendation.itemIds
              .map((id) => itemsById[id])
              .whereType<Map<String, dynamic>>()
              .toList();
      if (recommendedItems.isEmpty) {
        throw const FormatException(
          'The AI did not select any of your saved wardrobe photos.',
        );
      }

      if (!mounted) return;
      setState(() {
        _recommendationMessage = recommendation.message;
        _recommendedItems = recommendedItems;
        _isRecommending = false;
      });
    } catch (error, stackTrace) {
      debugPrint('Could not generate an outfit recommendation: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _recommendationError =
            error is StateError
                ? error.message.toString()
                : error is FormatException
                ? error.message
                : 'Could not get a recommendation. Check your connection and try again.';
        _isRecommending = false;
      });
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage(text: msg, isUser: false, isError: true));
      _isLoading = false;
    });
    _scrollToBottom();
  }

  Widget _buildRecommendationTab() {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Get an outfit from your wardrobe',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'AI uses item details to choose an outfit. Your photos stay on this device.',
            style: TextStyle(color: colors.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _occasionController,
            maxLength: 100,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'Occasion or style (optional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _isRecommending ? null : _generateRecommendation,
            icon:
                _isRecommending
                    ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : const Icon(Icons.auto_awesome_rounded),
            label: Text(
              _isRecommending
                  ? 'Choosing your outfit...'
                  : 'Recommend an outfit',
            ),
          ),
          const SizedBox(height: 16),
          Expanded(child: _buildRecommendationResult()),
        ],
      ),
    );
  }

  Widget _buildRecommendationResult() {
    final colors = Theme.of(context).colorScheme;
    if (_isRecommending) {
      return Center(child: CircularProgressIndicator(color: colors.primary));
    }

    if (_recommendationError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            _recommendationError!,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.error),
          ),
        ),
      );
    }

    if (!_hasRequestedRecommendation || _recommendationMessage == null) {
      return Center(
        child: Text(
          'Ask for an outfit to see matching photos from your wardrobe.',
          textAlign: TextAlign.center,
          style: TextStyle(color: colors.onSurfaceVariant),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                _recommendationMessage!,
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Your outfit',
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _recommendedItems.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder:
                  (context, index) =>
                      _buildRecommendedItemCard(_recommendedItems[index]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecommendedItemCard(Map<String, dynamic> item) {
    final colors = Theme.of(context).colorScheme;
    final imagePath = item['imagePath']?.toString() ?? '';
    final imageProvider = StorageService.imageProviderForPath(imagePath);
    final title = item['category']?.toString().trim();
    final subtitle = item['brand']?.toString().trim();

    return SizedBox(
      width: 160,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child:
                  imageProvider == null
                      ? Icon(
                        Icons.checkroom_rounded,
                        size: 44,
                        color: colors.onSurfaceVariant,
                      )
                      : Image(
                        image: imageProvider,
                        fit: BoxFit.cover,
                        errorBuilder:
                            (_, _, _) => Center(
                              child: Icon(
                                Icons.broken_image_outlined,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                      ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title == null || title.isEmpty ? 'Wardrobe item' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBubble(_ChatMessage message, int index) {
    final bool isUser = message.isUser;
    final bool isError = message.isError;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final Color bubbleColor = isUser ? Colors.black : Colors.white;
    final Color textColor = isUser ? Colors.white : Colors.black;

    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        final delay = (index * 50).clamp(0, 200).toDouble();
        final progress =
            (_animationController.value * 600 - delay).clamp(0.0, 600.0) /
            600.0;
        final opacity = progress.clamp(0.0, 1.0);
        final offset = Offset(0, 20 * (1 - progress.clamp(0.0, 1.0)));

        return Opacity(
          opacity: opacity,
          child: Transform.translate(
            offset: offset,
            child: Align(
              alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.78,
                ),
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: bubbleColor,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isUser ? 18 : 4),
                      bottomRight: Radius.circular(isUser ? 4 : 18),
                    ),
                    border: Border.all(
                      color:
                          isDarkMode && isUser
                              ? Colors.white
                              : Colors.black.withValues(alpha: 0.12),
                      width: isError ? 2 : 1,
                    ),
                  ),
                  child: SelectableText(
                    message.text,
                    style: TextStyle(
                      color: textColor,
                      fontSize: 16,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTypingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: softSage.withValues(alpha: 0.15),
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(4),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: softSage.withValues(alpha: 0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _TypingDot(delay: 0),
            const SizedBox(width: 4),
            _TypingDot(delay: 150),
            const SizedBox(width: 4),
            _TypingDot(delay: 300),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final textColor = Theme.of(context).colorScheme.onSurface;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: SlideTransition(
            position: _slideAnimation,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: forestInk.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.checkroom_outlined,
                    size: 56,
                    color: forestInk.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Ask me for outfit ideas!',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: forestInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Your wardrobe details and messages are sent to Groq AI for replies. Photos are not sent.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: textColor),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Send button built without a FloatingActionButton, so it has no Hero
  /// and can't clash with other screens' FABs during navigation.
  Widget _buildSendButton() {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow:
            _isLoading
                ? []
                : [
                  BoxShadow(
                    color: forestInk.withValues(alpha: 0.3),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
      ),
      child: Material(
        color:
            _isLoading
                ? Colors.grey
                : isDarkMode
                ? Colors.white
                : Colors.black,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _isLoading ? null : _sendMessage,
          child: SizedBox(
            width: 56,
            height: 56,
            child: Icon(
              Icons.send_rounded,
              color: isDarkMode ? Colors.black : Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int itemCount = _messages.length + (_isLoading ? 1 : 0);
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final colors = Theme.of(context).colorScheme;
    final textColor = isDarkMode ? Colors.white : Colors.black;
    final inputColor = isDarkMode ? Colors.black : Colors.white;

    return WeatherScaffold(
      title: 'AI Stylist',
      showWeather: true,
      drawer: const AppDrawer(),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Material(
                color: weatherSurface,
                borderRadius: BorderRadius.circular(18),
                child: TabBar(
                  controller: _tabController,
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicatorPadding: const EdgeInsets.all(4),
                  indicator: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  labelColor: colors.onSurface,
                  unselectedLabelColor: colors.onSurfaceVariant,
                  labelStyle: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  tabs: const [
                    Tab(
                      icon: Icon(Icons.chat_bubble_outline_rounded, size: 18),
                      text: 'Chat with AI',
                    ),
                    Tab(
                      icon: Icon(Icons.checkroom_rounded, size: 18),
                      text: 'AI Dress Recommendations',
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  Column(
                    children: [
                      Expanded(
                        child:
                            itemCount == 0
                                ? _buildEmptyState()
                                : ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.all(16),
                                  itemCount: itemCount,
                                  itemBuilder: (context, index) {
                                    if (index == _messages.length) {
                                      return _buildTypingBubble();
                                    }
                                    return _buildBubble(
                                      _messages[index],
                                      index,
                                    );
                                  },
                                ),
                      ),
                      Container(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        decoration: BoxDecoration(
                          color: Colors.transparent,
                          border: Border(
                            top: BorderSide(
                              color: softSage.withValues(alpha: 0.2),
                              width: 1,
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: inputColor,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: softSage.withValues(alpha: 0.3),
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: forestInk.withValues(alpha: 0.04),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: TextField(
                                  controller: _controller,
                                  minLines: 1,
                                  maxLines: 4,
                                  textInputAction: TextInputAction.send,
                                  textCapitalization:
                                      TextCapitalization.sentences,
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 16,
                                  ),
                                  decoration: InputDecoration(
                                    hintText:
                                        'Ask about your saved wardrobe...',
                                    hintStyle: TextStyle(color: textColor),
                                    filled: true,
                                    fillColor: Colors.transparent,
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 12,
                                    ),
                                  ),
                                  onSubmitted: (_) => _sendMessage(),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            _buildSendButton(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  _buildRecommendationTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypingDot extends StatefulWidget {
  final int delay;

  const _TypingDot({required this.delay});

  @override
  State<_TypingDot> createState() => _TypingDotState();
}

class _TypingDotState extends State<_TypingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1200),
      vsync: this,
    )..repeat(reverse: true);

    Future.delayed(Duration(milliseconds: widget.delay), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.scale(
          scale: 0.5 + 0.5 * _controller.value,
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: forestInk.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}
