import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../qr/data/model/read_student_classes/read_student_classes_response_model.dart';
import '../../../qr/data/model/read_student_classes/student_mini_model.dart';
import '../../../qr/presentation/bloc/read_student_classes/read_student_classes_bloc.dart';
import '../../../student_grade/presentation/bloc/student_grade/student_grade_bloc.dart';
import '../../../students/data/models/student_classes_model/student_class_model.dart';
import '../../data/models/get_class_with_grade_model/class_category_fee_data_model.dart';
import '../../data/models/get_class_with_grade_model/fee_option_data_model.dart';
import '../../data/models/get_class_with_grade_model/student_class_data_model.dart';
import '../../data/models/store_student_class_enrollment/create_student_class_enrollment_model.dart';
import '../../data/models/store_student_class_enrollment/create_student_request_class_model.dart';
import '../bloc/class_room/class_room_bloc.dart';

class CreateStudentClasses extends StatefulWidget {
  final ReadStudentClassesResponseModel readStudentClassesState;

  const CreateStudentClasses({
    super.key,
    required this.readStudentClassesState,
  });

  @override
  State<CreateStudentClasses> createState() => _CreateStudentClassesState();
}

class _CreateStudentClassesState extends State<CreateStudentClasses> {
  late ReadStudentClassesResponseModel _currentReadStudentClassesState;

  int? _selectedGradeId;
  int? _selectedClassId;
  int? _selectedCategoryFeeId;
  int? _selectedFeeOptionId;

  bool _isStudentFreeCard = false;

  /// "+ New fee" in the fee option list: a half card / special fee typed
  /// here becomes a fee option of the class on the server.
  static const int _newFeeOptionId = -1;
  final TextEditingController _newFeeLabel = TextEditingController();
  final TextEditingController _newFeeAmount = TextEditingController();
  final TextEditingController _newFeeReason = TextEditingController();

  bool get _isNewFee => _selectedFeeOptionId == _newFeeOptionId;

  List<StudentClassDataModel> _availableClasses = [];
  List<ClassCategoryFeeDataModel> _availableCategoryFees = [];
  List<FeeOptionDataModel> _availableFeeOptions = [];

  @override
  void initState() {
    super.initState();

    _currentReadStudentClassesState = widget.readStudentClassesState;

    context.read<StudentGradeBloc>().add(GetStudentGradesEvent());
  }

  @override
  void dispose() {
    _newFeeLabel.dispose();
    _newFeeAmount.dispose();
    _newFeeReason.dispose();
    super.dispose();
  }

  void _showSnack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _formatDate(DateTime? value) {
    if (value == null) return '-';

    return "${value.year.toString().padLeft(4, '0')}-"
        "${value.month.toString().padLeft(2, '0')}-"
        "${value.day.toString().padLeft(2, '0')}";
  }

  String _getRefreshKey() {
    final student = _currentReadStudentClassesState.student;

    final customId = student?.customId?.toString().trim();

    if (customId != null && customId.isNotEmpty) {
      return customId;
    }

    return '';
  }

  void _refreshStudentClasses() {
    final refreshKey = _getRefreshKey();

    if (refreshKey.isEmpty) {
      _showSnack('Student ID not found');
      return;
    }

    context.read<ReadStudentClassesBloc>().add(
      ReadStudentClassesRequested(qrCode: refreshKey),
    );
  }

  void _resetSelectionsAfterGradeChange(int? gradeId) {
    setState(() {
      _selectedGradeId = gradeId;

      _selectedClassId = null;
      _selectedCategoryFeeId = null;
      _selectedFeeOptionId = null;

      _availableClasses = [];
      _availableCategoryFees = [];
      _availableFeeOptions = [];
    });
  }

  void _onCategoryChanged(int? categoryFeeId) {
    ClassCategoryFeeDataModel? selectedCategory;

    try {
      selectedCategory = _availableCategoryFees.firstWhere(
        (item) => item.classCategoryFeeId == categoryFeeId,
      );
    } catch (_) {
      selectedCategory = null;
    }

    setState(() {
      _selectedCategoryFeeId = categoryFeeId;

      _selectedFeeOptionId = null;

      _availableFeeOptions = selectedCategory?.feeOptions ?? [];
    });
  }

  void _onFeeOptionChanged(int? feeOptionId) {
    setState(() {
      _selectedFeeOptionId = feeOptionId;
    });
  }

  void _onFreeCardChanged(bool value) {
    setState(() {
      _isStudentFreeCard = value;
    });
  }

  StudentClassDataModel? _getSelectedClassData() {
    try {
      return _availableClasses.firstWhere(
        (item) => item.classId == _selectedClassId,
      );
    } catch (_) {
      return null;
    }
  }

  ClassCategoryFeeDataModel? _getSelectedCategoryData() {
    try {
      return _availableCategoryFees.firstWhere(
        (item) => item.classCategoryFeeId == _selectedCategoryFeeId,
      );
    } catch (_) {
      return null;
    }
  }

  FeeOptionDataModel? _getSelectedFeeOption() {
    try {
      return _availableFeeOptions.firstWhere(
        (item) => item.id == _selectedFeeOptionId,
      );
    } catch (_) {
      return null;
    }
  }

  String? _getSelectedClassName() {
    final selectedClass = _getSelectedClassData();

    if (selectedClass == null) return null;

    final medium = selectedClass.medium;

    return medium.isEmpty
        ? selectedClass.className
        : '${selectedClass.className} ($medium)';
  }

  String? _getSelectedCategoryName() {
    return _getSelectedCategoryData()?.categoryName;
  }

  String? _getSelectedFeeOptionName() {
    if (_isNewFee) {
      final label = _newFeeLabel.text.trim();
      return label.isEmpty ? 'Special ${_newFeeAmount.text.trim()}' : label;
    }

    return _getSelectedFeeOption()?.label;
  }

  String _generateAutoNote() {
    final student = _currentReadStudentClassesState.student;

    final studentName = student?.initialName?.trim().isNotEmpty == true
        ? student!.initialName!.trim()
        : 'Student';

    final className = _getSelectedClassName() ?? '-';

    final categoryName = _getSelectedCategoryName() ?? '-';

    final feeOptionName = _getSelectedFeeOptionName() ?? '-';

    final gradeName = student?.gradeName ?? '-';

    final noteParts = <String>[
      'Student: $studentName',
      'Grade: $gradeName',
      'Class: $className',
      'Category: $categoryName',
      'Fee Option: $feeOptionName',
    ];

    if (_isStudentFreeCard) {
      noteParts.add('Free card enabled');
    }

    return noteParts.join(' | ');
  }

  void _loadClassesForGrade(int? gradeId) {
    if (gradeId == null) return;

    context.read<ClassRoomBloc>().add(
      LoadClassesByGradeEvent(gradeId: gradeId.toString()),
    );
  }

  void _showViewClassesSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) {
        return DraggableScrollableSheet(
          initialChildSize: 0.9,
          minChildSize: 0.65,
          maxChildSize: 0.96,
          builder: (context, scrollController) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 8),

                  Container(
                    width: 52,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),

                  const SizedBox(height: 12),

                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'Student Enrolled Classes',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),

                  const Divider(height: 1),

                  Expanded(
                    child: SingleChildScrollView(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      child: _buildViewClassesSection(),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildStudentHeader(StudentMiniModel? student) {
    final imgUrl = student?.imgUrl;
    final name = student?.initialName ?? '-';

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(12),
        boxShadow: AppColors.mediumShadow,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 34,
            backgroundColor: Colors.white,
            backgroundImage: (imgUrl != null && imgUrl.isNotEmpty)
                ? NetworkImage(imgUrl)
                : null,
            child: (imgUrl == null || imgUrl.isEmpty)
                ? const Icon(Icons.person_rounded, size: 34)
                : null,
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),

                const SizedBox(height: 4),

                Text(
                  'ID: ${student?.customId ?? '-'}',
                  style: const TextStyle(color: Colors.white70),
                ),

                const SizedBox(height: 2),

                Text(
                  'Grade: ${student?.gradeName ?? '-'}',
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddClassSection() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: AppColors.softShadow,
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.playlist_add_rounded,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),

                const SizedBox(width: 12),

                const Expanded(
                  child: Text(
                    'Assign New Class',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 18),

            // --------------------------------------------------
            // GRADE
            // --------------------------------------------------
            _label('Select Grade'),

            const SizedBox(height: 8),

            BlocBuilder<StudentGradeBloc, StudentGradeState>(
              builder: (context, state) {
                if (state is StudentGradeLoading) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                if (state is StudentGradeLoaded) {
                  return DropdownButtonFormField<int>(
                    initialValue: _selectedGradeId,
                    isExpanded: true,
                    decoration: _fieldDecoration('Choose a grade'),
                    items: state.grades.map((grade) {
                      return DropdownMenuItem<int>(
                        value: grade.gradeId,
                        child: Text('Grade ${grade.gradeName}'),
                      );
                    }).toList(),
                    onChanged: (value) {
                      _resetSelectionsAfterGradeChange(value);

                      _loadClassesForGrade(value);
                    },
                  );
                }

                if (state is StudentGradeError) {
                  return _errorBox(state.message);
                }

                return const SizedBox();
              },
            ),

            const SizedBox(height: 16),

            // --------------------------------------------------
            // CLASS
            // --------------------------------------------------
            _label('Select Class'),

            const SizedBox(height: 8),

            BlocBuilder<ClassRoomBloc, ClassRoomState>(
              builder: (context, state) {
                // Backend returns only the classes of the user's branches;
                // the enrollment takes its branch from the selected class.
                final classItems = state is ClassRoomLoaded
                    ? state.response.data
                    : _availableClasses;

                if (_selectedGradeId == null) {
                  return DropdownButtonFormField<int>(
                    initialValue: null,
                    isExpanded: true,
                    decoration: _fieldDecoration('Select grade first'),
                    items: const [],
                    onChanged: null,
                  );
                }

                if (state is ClassRoomLoading) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                if (state is ClassRoomError) {
                  return _errorBox(state.message);
                }

                return DropdownButtonFormField<int>(
                  // new key = fresh dropdown when the parent choice changes
                  key: ValueKey('class-$_selectedGradeId'),
                  initialValue: _selectedClassId,
                  isExpanded: true,
                  itemHeight: null,
                  decoration: _fieldDecoration(
                    classItems.isEmpty
                        ? 'No classes available'
                        : 'Choose a class',
                  ),
                  items: classItems.map<DropdownMenuItem<int>>((classItem) {
                    final teacher = (classItem.teacherName).toString();

                    return DropdownMenuItem<int>(
                      value: classItem.classId,
                      child: SizedBox(
                        width: double.infinity,
                        child: RichText(
                          overflow: TextOverflow.ellipsis,
                          maxLines: 2,
                          text: TextSpan(
                            style: DefaultTextStyle.of(context).style,
                            children: [
                              TextSpan(
                                text:
                                    '${classItem.className} (${classItem.medium})\n',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: Colors.black,
                                ),
                              ),
                              TextSpan(
                                text: classItem.branchName == null
                                    ? teacher
                                    : '$teacher • ${classItem.branchName}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: classItems.isEmpty
                      ? null
                      : (value) {
                          StudentClassDataModel? selectedClass;

                          for (final item in classItems) {
                            if (item.classId == value) {
                              selectedClass = item;
                              break;
                            }
                          }

                          setState(() {
                            _selectedClassId = value;

                            _selectedCategoryFeeId = null;
                            _selectedFeeOptionId = null;

                            _availableCategoryFees =
                                selectedClass?.categoryFees ?? [];

                            _availableFeeOptions = [];
                          });

                          debugPrint(
                            'SELECTED CLASS: ${selectedClass?.className}',
                          );

                          debugPrint(
                            'CATEGORY COUNT: ${selectedClass?.categoryFees.length ?? 0}',
                          );

                          for (final category
                              in selectedClass?.categoryFees ?? []) {
                            debugPrint('CATEGORY: ${category.categoryName}');
                          }
                        },
                );
              },
            ),

            const SizedBox(height: 16),

            // --------------------------------------------------
            // CATEGORY
            // --------------------------------------------------
            _label('Select Category'),

            const SizedBox(height: 8),

            DropdownButtonFormField<int>(
              // new key = fresh dropdown when the parent choice changes
              key: ValueKey('category-$_selectedClassId'),
              initialValue: _selectedCategoryFeeId,
              isExpanded: true,
              decoration: _fieldDecoration(
                _selectedClassId == null
                    ? 'Select class first'
                    : _availableCategoryFees.isEmpty
                    ? 'No categories available'
                    : 'Choose category',
              ),
              items: _availableCategoryFees.map<DropdownMenuItem<int>>((
                category,
              ) {
                return DropdownMenuItem<int>(
                  value: category.classCategoryFeeId,
                  child: Text(category.categoryName),
                );
              }).toList(),
              onChanged: _availableCategoryFees.isEmpty
                  ? null
                  : _onCategoryChanged,
            ),

            const SizedBox(height: 16),

            // --------------------------------------------------
            // FEE OPTION
            // --------------------------------------------------
            _label('Select Fee Option'),

            const SizedBox(height: 8),

            DropdownButtonFormField<int>(
              // new key = fresh dropdown when the parent choice changes
              key: ValueKey('fee-$_selectedCategoryFeeId'),
              initialValue: _selectedFeeOptionId,
              isExpanded: true,
              decoration: _fieldDecoration(
                _selectedCategoryFeeId == null
                    ? 'Select category first'
                    : _availableFeeOptions.isEmpty
                    ? 'No fee options available'
                    : 'Choose fee option',
              ),
              items: [
                ..._availableFeeOptions.map<DropdownMenuItem<int>>((option) {
                  return DropdownMenuItem<int>(
                    value: option.id,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            option.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'LKR ${option.fee.toStringAsFixed(2)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  );
                }),
                const DropdownMenuItem<int>(
                  value: _newFeeOptionId,
                  child: Row(
                    children: [
                      Icon(
                        Icons.add_circle_outline,
                        size: 18,
                        color: AppColors.primary,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'New fee (half card / special fee)',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              onChanged: _selectedCategoryFeeId == null
                  ? null
                  : _onFeeOptionChanged,
            ),

            // --------------------------------------------------
            // NEW FEE (made as a fee option of the class)
            // --------------------------------------------------
            if (_isNewFee) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _newFeeLabel,
                maxLength: 100,
                decoration: _fieldDecoration('Name (e.g. Half card)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _newFeeAmount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: _fieldDecoration('Monthly fee (LKR)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _newFeeReason,
                maxLength: 200,
                decoration: _fieldDecoration('Reason (optional)'),
              ),
              const Text(
                'This fee is added to the class fee options, so you can choose it for other students too.',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            ],

            // --------------------------------------------------
            // SELECTED FEE PREVIEW
            // --------------------------------------------------
            if (_getSelectedFeeOption() != null) ...[
              const SizedBox(height: 12),

              _buildSelectedFeePreview(),
            ],

            const SizedBox(height: 16),

            // --------------------------------------------------
            // FREE CARD
            // --------------------------------------------------
            _label('Student Free Card'),

            const SizedBox(height: 8),

            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xfff8fafc),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _isStudentFreeCard ? 'Enabled' : 'Disabled',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _isStudentFreeCard
                            ? AppColors.success
                            : AppColors.darkLight,
                      ),
                    ),
                  ),

                  Switch(
                    value: _isStudentFreeCard,
                    activeThumbColor: AppColors.primary,
                    onChanged: _onFreeCardChanged,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // --------------------------------------------------
            // ADD CLASS
            // --------------------------------------------------
            BlocBuilder<ClassRoomBloc, ClassRoomState>(
              builder: (context, state) {
                final isLoading = state is ClassRoomCreateLoading;

                return SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: isLoading ? null : _submitEnrollment,
                    icon: isLoading
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.add),
                    label: Text(isLoading ? 'Adding...' : 'Add Class'),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedFeePreview() {
    final option = _getSelectedFeeOption();

    if (option == null) {
      return const SizedBox();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: .15)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: .10),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.payments_outlined,
              color: AppColors.primary,
              size: 20,
            ),
          ),

          const SizedBox(width: 10),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Selected Fee',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  option.label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),

          Text(
            'LKR ${option.fee.toStringAsFixed(2)}',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
        ],
      ),
    );
  }

  void _submitEnrollment() {
    final studentId = _currentReadStudentClassesState.student?.id;

    if (studentId == null) {
      _showSnack('Student not found');
      return;
    }

    if (_selectedGradeId == null) {
      _showSnack('Please select a grade');
      return;
    }

    if (_selectedClassId == null) {
      _showSnack('Please select a class');
      return;
    }

    if (_selectedCategoryFeeId == null) {
      _showSnack('Please select a category');
      return;
    }

    if (_selectedFeeOptionId == null) {
      _showSnack('Please select a fee option');
      return;
    }

    double? newFee;
    if (_isNewFee) {
      newFee = double.tryParse(_newFeeAmount.text.trim().replaceAll(',', ''));
      if (newFee == null || newFee < 0) {
        _showSnack('Enter the new fee amount');
        return;
      }
    }

    final autoNote = _generateAutoNote();

    final enrollmentModel = CreateStudentClassEnrollmentModel(
      studentId: studentId,
      studentClassId: _selectedClassId!,
      classCategoryFeeId: _selectedCategoryFeeId!,
      classCategoryFeeOptionId: _isNewFee ? 0 : _selectedFeeOptionId!,
      newFeeOption: _isNewFee
          ? {
              'label': _newFeeLabel.text.trim(),
              'fee': newFee,
              'reason': _newFeeReason.text.trim(),
            }
          : null,
      isFreeCard: _isStudentFreeCard,
      note: autoNote,
    );

    context.read<ClassRoomBloc>().add(
      CreateStudentClassEnrollmentEvent(
        request: CreateStudentClassRequestModel(
          classEnrollmentModel: enrollmentModel,
        ),
      ),
    );
  }

  Widget _buildViewClassesSection() {
    final classes = _currentReadStudentClassesState.data;

    final activeClasses = classes.where((e) => e.isActive == true).toList();

    final inactiveClasses = classes.where((e) => e.isActive == false).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionTitle(
          title: 'Active Classes',
          count: activeClasses.length,
          color: AppColors.success,
        ),

        const SizedBox(height: 10),

        activeClasses.isEmpty
            ? _buildEmptyCard('No active classes')
            : Column(
                children: activeClasses
                    .map((item) => _buildClassCard(item, true))
                    .toList(),
              ),

        const SizedBox(height: 20),

        _buildSectionTitle(
          title: 'Inactive Classes',
          count: inactiveClasses.length,
          color: AppColors.danger,
        ),

        const SizedBox(height: 10),

        inactiveClasses.isEmpty
            ? _buildEmptyCard('No inactive classes')
            : Column(
                children: inactiveClasses
                    .map((item) => _buildClassCard(item, false))
                    .toList(),
              ),
      ],
    );
  }

  Widget _buildSectionTitle({
    required String title,
    required int count,
    required Color color,
  }) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(100),
          ),
        ),

        const SizedBox(width: 8),

        Text(
          '$title ($count)',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }

  Widget _buildClassCard(StudentClassModel item, bool isActive) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive
              ? AppColors.success.withValues(alpha: 0.20)
              : AppColors.danger.withValues(alpha: 0.20),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.textSecondary.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.className,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),

              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.success.withValues(alpha: 0.12)
                      : AppColors.danger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  isActive ? 'Active' : 'Inactive',
                  style: TextStyle(
                    color: isActive ? AppColors.success : AppColors.danger,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),

              const SizedBox(width: 6),

              Container(
                decoration: BoxDecoration(
                  color: isActive
                      ? AppColors.danger.withValues(alpha: 0.10)
                      : AppColors.success.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: IconButton(
                  tooltip: isActive ? 'Deactivate Class' : 'Activate Class',
                  icon: Icon(
                    isActive
                        ? Icons.toggle_off_outlined
                        : Icons.toggle_on_outlined,
                    color: isActive ? AppColors.danger : AppColors.success,
                    size: 28,
                  ),
                  onPressed: () {
                    context.read<ClassRoomBloc>().add(
                      ToggleClassStatusEvent(enrollmentId: item.enrollmentId),
                    );
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _infoChip('Class', item.className),
              _infoChip('Grade', item.gradeName),
              _infoChip('Category', item.categoryName),
            ],
          ),

          const SizedBox(height: 12),

          _infoRow(Icons.person_outline, 'Teacher', item.teacherName),

          _infoRow(
            Icons.price_check_outlined,
            'Final Fee',
            'LKR ${item.finalFee.toStringAsFixed(2)}',
          ),

          _infoRow(
            Icons.calendar_month_outlined,
            'Registered Date',
            _formatDate(item.registeredDate),
          ),

          _infoRow(
            Icons.local_activity_outlined,
            'Free Card',
            item.isFreeCard ? 'Yes' : 'No',
          ),
        ],
      ),
    );
  }

  Widget _infoChip(String title, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xfff8fafc),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$title: $value',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.darkLight,
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String title, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.darkLight),

          const SizedBox(width: 8),

          Text('$title: ', style: const TextStyle(fontWeight: FontWeight.w600)),

          Expanded(
            child: Text(
              value,
              style: TextStyle(color: AppColors.darkLight),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Center(
        child: Text(
          text,
          style: TextStyle(color: AppColors.textSecondary, fontSize: 15),
        ),
      ),
    );
  }

  Widget _label(String text) {
    return Text(
      text,
      style: const TextStyle(
        fontWeight: FontWeight.w700,
        fontSize: 14,
        color: AppColors.dark,
      ),
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: const Color(0xfff8fafc),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  Widget _errorBox(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.2)),
      ),
      child: Text(
        message,
        style: const TextStyle(
          color: AppColors.danger,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final student = _currentReadStudentClassesState.student;

    return MultiBlocListener(
      listeners: [
        BlocListener<ClassRoomBloc, ClassRoomState>(
          listener: (context, state) {
            if (state is ClassRoomCreateSuccess) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Class enrolled successfully'),
                  backgroundColor: AppColors.success,
                ),
              );

              _refreshStudentClasses();
            }

            if (state is ClassRoomCreateError) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.message),
                  backgroundColor: AppColors.danger,
                ),
              );
            }

            if (state is ClassRoomStatusToggleSuccess) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.response.message),
                  backgroundColor: AppColors.success,
                ),
              );

              _refreshStudentClasses();
            }

            if (state is ClassRoomStatusToggleError) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(state.message),
                  backgroundColor: AppColors.danger,
                ),
              );
            }
          },
        ),

        BlocListener<ReadStudentClassesBloc, ReadStudentClassesState>(
          listener: (context, state) {
            if (state is ReadStudentClassesSuccess) {
              setState(() {
                _currentReadStudentClassesState = state.response;
              });
            }

            if (state is ReadStudentClassesError) {
              _showSnack(state.message);
            }
          },
        ),
      ],

      child: Scaffold(
        backgroundColor: AppColors.background,

        appBar: AppBar(
          title: const Text(
            'Student Classes',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              icon: const Icon(Icons.qr_code_2_sharp),
              onPressed: () {
                Navigator.pushNamed(context, '/attendance-scan');
              },
            ),
          ],
        ),

        floatingActionButton: FloatingActionButton.extended(
          onPressed: _showViewClassesSheet,
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          icon: const Icon(Icons.visibility_rounded),
          label: const Text(
            'View Classes',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),

        body: SingleChildScrollView(
          child: Column(
            children: [
              _buildStudentHeader(student),

              const SizedBox(height: 12),

              _buildAddClassSection(),

              const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }
}
